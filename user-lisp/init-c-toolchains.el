;;; init-c-toolchains.el --- Coexisting GCC/Clang single-file tools -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'project)
(require 'subr-x)

(defcustom my-c-toolchain 'gcc
  "Compiler family for standalone C/C++ files.  Each buffer may select its own."
  :type '(choice (const gcc) (const clang))
  :group 'tools)
(make-variable-buffer-local 'my-c-toolchain)

(defun my-c-toolchain-cxx-p ()
  "Whether the current source buffer is C++."
  (if (fboundp 'my-compile-cxx-p)
      (my-compile-cxx-p)
    (member (file-name-extension (or buffer-file-name ""))
            '("cpp" "cc" "cp" "cxx" "c++" "C" "cppm" "ixx"))))

(defun my-c-toolchain-compiler (cxx)
  "Return the selected compiler name, with CXX choosing the C++ driver."
  (if (eq my-c-toolchain 'clang)
      (if cxx "clang++" "clang")
    (if cxx "g++" "gcc")))

(defcustom my-c-toolchain-clangd-db-max-entries 200
  "Maximum number of entries retained in each fallback `compile_commands.json'."
  :type 'natnum
  :group 'tools)

(defconst my-c-toolchain--modes
  '(c-mode c-ts-mode c++-mode c++-ts-mode simpc-mode)
  "Major modes that use the fallback C/C++ clangd database.")

(defconst my-c-toolchain--external-config-files
  '("compile_commands.json" "compile_flags.txt" ".clangd")
  "Project-level clangd/compilation-database files that take precedence.")

(defvar my-c-toolchain--clangd-db-cache (make-hash-table :test #'equal)
  "In-memory cache of fallback clangd entries, keyed by database path.
Each value is a hash table mapping downcased source path to its entry plist.")

(defun my-c-toolchain--entry-equal-p (a b)
  "Return non-nil when compilation database entries A and B match."
  (and a b
       (equal (plist-get a :directory) (plist-get b :directory))
       (equal (plist-get a :file) (plist-get b :file))
       (equal (plist-get a :arguments) (plist-get b :arguments))))

(defun my-c-toolchain--external-config-p (&optional root)
  "Whether this source already has project-level clangd/build configuration.
When ROOT is non-nil, check build subdirectories relative to ROOT instead of
querying `project-current' again."
  (when buffer-file-name
    (or (locate-dominating-file
         buffer-file-name
         (lambda (dir)
           (cl-some (lambda (name)
                      (file-exists-p (expand-file-name name dir)))
                    my-c-toolchain--external-config-files)))
        (let ((base (or root
                        (when-let* ((project (project-current nil)))
                          (project-root project))
                        default-directory)))
          (cl-some (lambda (dir)
                     (file-exists-p (expand-file-name
                                     (concat dir "/compile_commands.json") base)))
                   '("build" "cmake-build-debug" "cmake-build-release" "out/build"))))))

(defun my-c-toolchain-update-clangd-db ()
  "Maintain an Emacs-only fallback database, without writing to source projects.
Explicit project compilation databases/configuration always take precedence."
  (when (and buffer-file-name
             (not (file-remote-p buffer-file-name))
             (member (file-name-extension buffer-file-name)
                     '("c" "C" "cc" "cp" "cpp" "cxx" "c++" "cppm" "ixx")))
    (let* ((project-root (when-let* ((project (project-current nil)))
                           (project-root project)))
           (config-root (or project-root default-directory)))
      (unless (my-c-toolchain--external-config-p config-root)
        (let* ((root (or project-root (file-name-directory buffer-file-name)))
               (cache-root (expand-file-name "clangd/compdb/"
                                             (if (boundp 'nn-directory) nn-directory
                                               (locate-user-emacs-file ".nn/"))))
               (dir (expand-file-name (secure-hash 'sha1 (expand-file-name root)) cache-root))
               (database (expand-file-name "compile_commands.json" dir))
               (cxx (my-c-toolchain-cxx-p))
               (compiler (executable-find (my-c-toolchain-compiler cxx)))
               (source (expand-file-name buffer-file-name)))
          (when compiler
            (let* ((source-key (downcase source))
                   (entry (list :directory (file-name-directory source)
                                :file source
                                :arguments (vector compiler
                                                   (if cxx "-std=c++20" "-std=c17")
                                                   "-Wall" "-Wextra" "-c" source)))
                   (db-exists (file-exists-p database))
                   (db-cache (if db-exists
                                 (gethash database my-c-toolchain--clangd-db-cache)
                               (remhash database my-c-toolchain--clangd-db-cache)
                               nil)))
              (if (and db-cache
                       (my-c-toolchain--entry-equal-p (gethash source-key db-cache) entry))
                  dir
                (let* ((old (when (and db-exists (file-readable-p database))
                              (ignore-errors
                                (with-temp-buffer
                                  (insert-file-contents database)
                                  (append (json-parse-buffer :object-type 'plist
                                                             :array-type 'array)
                                          nil)))))
                       (limit my-c-toolchain-clangd-db-max-entries)
                       (bounded-p (and (integerp limit) (> limit 0)))
                       (existing (cl-find-if
                                  (lambda (item)
                                    (equal (downcase (or (plist-get item :file) ""))
                                           source-key))
                                  old)))
                  (unless db-cache
                    (setq db-cache (make-hash-table :test #'equal))
                    (puthash database db-cache my-c-toolchain--clangd-db-cache))
                  (if (and existing
                           (my-c-toolchain--entry-equal-p existing entry)
                           (or (not bounded-p) (<= (length old) limit)))
                      (progn
                        (puthash source-key entry db-cache)
                        dir)
                    (let* ((filtered (cl-remove-if
                                      (lambda (item)
                                        (equal (downcase (or (plist-get item :file) ""))
                                               source-key))
                                      old))
                           (updated (cons entry filtered))
                           (evicted (when (and bounded-p (> (length updated) limit))
                                      (prog1 (nthcdr limit updated)
                                        (setq updated (cl-subseq updated 0 limit))))))
                      (make-directory dir t)
                      (let ((coding-system-for-write 'utf-8-unix))
                        (with-temp-file database
                          (insert (json-serialize (vconcat updated)))))
                      (dolist (item evicted)
                        (when-let* ((evicted-file (plist-get item :file)))
                          (remhash (downcase evicted-file) db-cache)))
                      (puthash source-key entry db-cache)
                      dir)))))))))))

(defun my-c-select-toolchain (toolchain)
  "Select GCC or Clang for this standalone source buffer, including Quickrun."
  (interactive
   (list (intern (completing-read "C/C++ compiler: " '("gcc" "clang") nil t))))
  (unless (and buffer-file-name
               (fboundp 'my-compile-lang)
               (memq (my-compile-lang) '(c cxx)))
    (user-error "Save this buffer as a .c or .cpp file first"))
  (when (or (my-compile-c-cmake-root) (my-compile-c-make-root))
    (user-error "This project uses CMake/Make; choose its compiler in the build configuration"))
  (unless (memq toolchain '(gcc clang)) (user-error "Choose gcc or clang"))
  (let ((compiler (if (eq toolchain 'clang)
                      (if (my-c-toolchain-cxx-p) "clang++" "clang")
                    (if (my-c-toolchain-cxx-p) "g++" "gcc"))))
    (unless (executable-find compiler) (user-error "Compiler not found: %s" compiler))
    (setq-local my-c-toolchain toolchain)
    (setq-local quickrun-option-cmdkey
                (if (my-c-toolchain-cxx-p)
                    (if (eq toolchain 'clang) "c++/clang++-c++20" "c++/g++-c++20")
                  (if (eq toolchain 'clang) "c/clang-c17" "c/gcc-c17")))
    (setq-local compile-command (my-compile-command))
    (my-c-toolchain-update-clangd-db)
    (message "This file: %s; C-c b b compile, C-c b r run, C-c b i interactive" compiler)))

(defun my-c-toolchain--eglot-managed-h ()
  "Update the fallback clangd database when Eglot manages a C/C++ buffer."
  (when (and (bound-and-true-p eglot--managed-mode)
             (apply #'derived-mode-p my-c-toolchain--modes))
    (my-c-toolchain-update-clangd-db)))

(add-hook 'eglot-managed-mode-hook #'my-c-toolchain--eglot-managed-h)

(provide 'init-c-toolchains)
;;; init-c-toolchains.el ends here
