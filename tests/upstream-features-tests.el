;;; upstream-features-tests.el --- Integration regression tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(defmacro nn-test-with-file (name text &rest body)
  "Visit a temporary NAME containing TEXT, then evaluate BODY."
  (declare (indent 2))
  `(let* ((dir (make-temp-file "nn-feature-" t))
          (file (expand-file-name ,name dir))
          (default-directory dir))
     (unwind-protect
         (progn
           (with-temp-file file (insert ,text))
           (with-current-buffer (find-file-noselect file)
             (unwind-protect (progn ,@body)
               (set-buffer-modified-p nil)
               (kill-buffer (current-buffer)))))
       (delete-directory dir t))))

(ert-deftest nn-00-features-remain-lazy ()
  (dolist (feature '(cape cmake-mode jai-mode emureader emureader-dyn magit-fast python))
    (should-not (featurep feature)))
  (should (assoc "nongnu-cn" package-archives))
  (should (get-buffer "*HOME*"))
  (should (bound-and-true-p evil-mode))
  (should (eq evil-default-state 'emacs)))

(ert-deftest nn-executable-cache-contract ()
  (let ((nn-executable-find-cache (make-hash-table :test #'equal))
        (nn-executable-find-context nil)
        (exec-path '("C:/Windows")) (calls 0)
        (env-path (getenv "PATH"))
        (test-file (make-temp-file "nn-executable-" nil ".exe")))
    (set-file-modes test-file #o700)
    (unwind-protect
        (let ((lookup (lambda (&rest _) (cl-incf calls) test-file)))
          (should (equal test-file (nn-executable-find-cached lookup "nn-cmd")))
          (nn-executable-find-cached lookup "nn-cmd")
          (should (= calls 1))
          (let ((exec-path '("C:/Windows/System32")))
            (nn-executable-find-cached lookup "nn-cmd"))
          (should (= calls 2))
          (setenv "PATH" (concat env-path path-separator "C:/nn-test"))
          (nn-executable-find-cached lookup "nn-cmd")
          (should (= calls 3))
          (nn-executable-find-cached lookup "nn-cmd" t)
          (should (= calls 4))
          (delete-file test-file)
          (nn-executable-find-cached (lambda (&rest _) (cl-incf calls) nil) "nn-cmd")
          (should (= calls 5))
          (should (= 0 (hash-table-count nn-executable-find-cache)))
          (dotimes (_ 2)
            (nn-executable-find-cached (lambda (&rest _) (cl-incf calls) nil) "absent"))
          (should (= calls 7)))
      (setenv "PATH" env-path)
      (when (file-exists-p test-file) (delete-file test-file)))))

(ert-deftest nn-executable-cache-bounded-and-relative ()
  (let ((nn-executable-find-cache (make-hash-table :test #'equal))
        (nn-executable-find-context nil)
        (exec-path '(nil)) (calls 0)
        (test-file (make-temp-file "nn-executable-" nil ".exe")))
    (set-file-modes test-file #o700)
    (unwind-protect
        (let ((lookup (lambda (&rest _) (cl-incf calls) test-file)))
          (nn-executable-find-cached lookup "nn-cmd")
          (let ((default-directory "C:/Windows/"))
            (nn-executable-find-cached lookup "nn-cmd"))
          (should (= calls 2))
          (dotimes (index 600)
            (nn-executable-find-cached lookup (format "nn-cmd-%s" index)))
          (should (<= (hash-table-count nn-executable-find-cache)
                      nn-executable-find-cache-limit)))
      (delete-file test-file))))

(ert-deftest nn-environment-preferences-idempotent ()
  (let* ((original-path (getenv "PATH"))
         (original-shell (getenv "SHELL"))
         (exec-path (copy-sequence exec-path))
         (shell-file-name shell-file-name)
         (nn-first-dir-PATH temporary-file-directory)
         (nn-w32-bash (executable-find "bash")))
    (unwind-protect
        (progn
          (nn-environment-initialize)
          (let ((applied (getenv "PATH")))
            (nn-environment-initialize)
            (should (equal applied (getenv "PATH"))))
          (should (equal (car exec-path)
                         (directory-file-name (expand-file-name temporary-file-directory)))))
      (setenv "PATH" original-path)
      (setenv "SHELL" original-shell)
      (nn-executable-find-cache-clear))))

(ert-deftest nn-cape-sources-work ()
  (require 'cape)
  (dolist (capf '(cape-file cape-elisp-block cape-keyword))
    (should (memq capf (default-value 'completion-at-point-functions))))
  (let* ((dir (make-temp-file "nn-cape-" t))
         (file (expand-file-name "candidate.txt" dir)))
    (unwind-protect
        (progn
          (with-temp-file file (insert "ok"))
          (with-temp-buffer
            (insert (expand-file-name "cand" dir))
            (let* ((capf (cape-file))
                   (prefix (buffer-substring-no-properties (nth 0 capf) (nth 1 capf))))
              (should (member "candidate.txt"
                              (all-completions prefix (nth 2 capf)))))))
      (delete-directory dir t)))
  (with-temp-buffer
    (js-mode)
    (insert "funct")
    (let* ((capf (cape-keyword))
           (prefix (buffer-substring-no-properties (nth 0 capf) (nth 1 capf))))
      (should (member "function" (all-completions prefix (nth 2 capf)))))))

(ert-deftest nn-js-ts-mode-selection-and-fallback ()
  (dolist (entry '(("sample.js" . js-ts-mode) ("sample.jsx" . js-ts-mode)
                   ("sample.mjs" . js-ts-mode) ("sample.cjs" . js-ts-mode)
                   ("sample.ts" . typescript-ts-mode) ("sample.mts" . typescript-ts-mode)
                   ("sample.cts" . typescript-ts-mode) ("sample.tsx" . tsx-ts-mode)))
    (nn-test-with-file (car entry) "const number = 1;\n"
      (should (eq major-mode (cdr entry)))
      (font-lock-ensure)))
  (let ((nn-javascript-use-treesit nil))
    (nn-test-with-file "fallback.tsx" "const node = <div />;\n"
      (should (eq major-mode 'web-mode))))
  (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) nil)))
    (nn-test-with-file "missing-grammar.ts" "let number = 1;\n"
      (should (eq major-mode 'web-mode)))))

(ert-deftest nn-ts-tsx-jsdoc-highlighting ()
  (dolist (name '("sample.ts" "sample.tsx"))
    (nn-test-with-file name "/** @param {number} value a value */\nconst value = 1;\n"
      (font-lock-ensure)
      (should (cl-find 'jsdoc (treesit-parser-list nil nil t) :key #'treesit-parser-language))
      (goto-char (point-min))
      (search-forward "@param")
      (let ((face (get-text-property (1- (point)) 'face)))
        (should (or (eq face 'font-lock-constant-face)
                    (memq 'font-lock-constant-face (and (listp face) face))))))))

(ert-deftest nn-cmake-jai-python-modes ()
  (nn-test-with-file "CMakeLists.txt" "cmake_minimum_required(VERSION 3.20)\n"
    (should (eq major-mode 'cmake-mode)))
  (nn-test-with-file "module.cmake" "set(NAME hello)\n"
    (should (eq major-mode 'cmake-mode)))
  (nn-test-with-file "sample.jai" "main :: () { print(\"hello\"); }\n"
    (should (eq major-mode 'jai-mode))
    (font-lock-ensure))
  (nn-test-with-file "sample.py" "print('hello')\n"
    (should (derived-mode-p 'python-mode 'python-ts-mode))
    (should (member "PYTHON_BASIC_REPL=1" python-shell-process-environment))
    (should-not python-check-command)
    (should-not python-indent-guess-indent-offset-verbose))
  (nn-test-with-file "Pipfile" "[packages]\n"
    (should (derived-mode-p 'conf-mode))))

(ert-deftest nn-home-does-not-hide-files ()
  (nn-test-with-file "keep.txt" "hello\n"
    (let ((original (current-buffer)))
      (switch-to-buffer original)
      (nn-home-init)
      (should (eq original (current-buffer))))))

(ert-deftest nn-winner-restores-window-layout ()
  (winner-mode 1)
  (save-window-excursion
    (delete-other-windows)
    (switch-to-buffer (get-buffer-create "nn-winner-first"))
    (let ((this-command 'nn-test-first-layout)) (winner-save-unconditionally))
    (split-window-right)
    (other-window 1)
    (switch-to-buffer (get-buffer-create "nn-winner-second"))
    (let ((this-command 'split-window-right)) (winner-save-unconditionally))
    (delete-other-windows)
    (let ((this-command 'delete-other-windows)) (winner-save-unconditionally))
    (winner-undo)
    (should (= 2 (length (window-list))))))

(ert-deftest nn-column-guide-stipple ()
  (with-temp-buffer
    (display-fill-column-indicator-mode 1)
    (should (= display-fill-column-indicator-character ?\s))
    (when (display-graphic-p)
      (let ((stipple (face-attribute 'fill-column-indicator :stipple)))
        (should (consp stipple))
        (should (= (length (nth 2 stipple)) (/ (+ (car stipple) 7) 8))))))
  (with-temp-buffer
    (let ((text-scale-mode-amount 1))
      (run-hooks 'text-scale-mode-hook))))

(ert-deftest nn-fold-persistence-validation-and-no-rewrite ()
  (let ((hideshow-savefold-directory (make-temp-file "nn-fold-cache-" t))
        (hideshow-savefold--fpath-to-attr-table (make-hash-table :test #'equal)))
    (unwind-protect
        (nn-test-with-file "sample.el" "(defun sample ()\n  (message \"hello\"))\n"
          (hideshow-savefold-mode 1)
          (hs-minor-mode 1)
          (goto-char (point-min))
          (hs-hide-block)
          (hideshow-savefold--save)
          (let* ((path (hideshow-savefold--attr-table-fpath buffer-file-name))
                 (saved (hideshow-savefold--collect-folds)) (writes 0))
            (should (file-exists-p path))
            (cl-letf (((symbol-function 'hideshow-savefold--write-attrs)
                       (lambda (&rest _) (cl-incf writes))))
              (hideshow-savefold--save)
              (should (= writes 0)))
            (hs-show-all)
            (hideshow-savefold--restore)
            (should (equal saved (hideshow-savefold--collect-folds)))
            (hs-show-all)
            (hideshow-savefold--set-attr hideshow-savefold--folds-attr
                                        (append saved '((-1 999999 code) (5 2 code) ("x" 8 code))))
            (hideshow-savefold--restore)
            (should (equal saved (hideshow-savefold--collect-folds)))
            (hs-show-all)
            (hideshow-savefold--save)
            (should-not (file-exists-p path))
            (should-not (gethash buffer-file-name hideshow-savefold--fpath-to-attr-table))))
      (delete-directory hideshow-savefold-directory t))))

(ert-deftest nn-fold-corrupt-input-and-modified-buffer ()
  (let ((hideshow-savefold-directory (make-temp-file "nn-fold-cache-" t))
        (hideshow-savefold--fpath-to-attr-table (make-hash-table :test #'equal)))
    (unwind-protect
        (nn-test-with-file "sample.el" "(defun sample ()\n  (message \"hello\"))\n"
          (hs-minor-mode 1)
          (let ((path (hideshow-savefold--attr-table-fpath buffer-file-name)))
            (dolist (data '("(" "42" "(wrong table)"
                            "#s(hash-table test eq data (hideshow-savefold-folds #1=((1 2 code) . #1#)))"))
              (clrhash hideshow-savefold--fpath-to-attr-table)
              (with-temp-file path (insert data))
              (should (hash-table-p (hideshow-savefold--get-attr-table buffer-file-name)))
              (should-not (hideshow-savefold--get-attr hideshow-savefold--folds-attr)))
            (with-temp-file path (insert "keep modified buffer cache"))
            (set-buffer-modified-p t)
            (hideshow-savefold--save)
            (should (equal "keep modified buffer cache"
                           (with-temp-buffer (insert-file-contents path) (buffer-string))))))
      (delete-directory hideshow-savefold-directory t))))

(ert-deftest nn-fold-global-mode-does-not-toggle-between-files ()
  (dotimes (index 3)
    (nn-test-with-file (format "sample%s.el" index) "(message \"hello\")\n"
      (should hideshow-savefold-mode)
      (should (memq #'hideshow-savefold--kill-buffer kill-buffer-hook)))))

(ert-deftest nn-magit-fast-real-status-and-refresh ()
  (require 'magit)
  (should (bound-and-true-p magit-fast-mode))
  (let* ((dir (make-temp-file "nn-magit-" t)) (default-directory dir)
         (filename "文件 with space.txt"))
    (unwind-protect
        (progn
          (should (= 0 (call-process "git" nil nil nil "init" "--quiet")))
          (call-process "git" nil nil nil "config" "user.name" "Test")
          (call-process "git" nil nil nil "config" "user.email" "test@example.invalid")
          (with-temp-file filename (insert "initial\n"))
          (should (= 0 (call-process "git" nil nil nil "add" "--all")))
          (should (= 0 (call-process "git" nil nil nil "commit" "--quiet" "-m" "initial")))
          (with-temp-file filename (insert "changed\n"))
          (with-temp-file "untracked 文件.txt" (insert "new\n"))
          (magit-status-setup-buffer dir)
          (let ((buffer (current-buffer)))
            (unwind-protect
                (progn
                  (should (string-match-p (regexp-quote filename) (buffer-string)))
                  (let ((calls 0)
                        (original (symbol-function 'nn-magit-fast-porcelain-parse)))
                    (cl-letf (((symbol-function 'nn-magit-fast-porcelain-parse)
                               (lambda () (cl-incf calls) (funcall original))))
                      (magit-refresh-buffer)
                      (should (= calls 1))))
                  (should (= 0 (magit-call-git "add" "--" filename)))
                  (magit-refresh-buffer)
                  (let ((status (nn-magit-fast-porcelain-parse)))
                    (should (assoc "M" (plist-get status :staged)))
                    (should-not (plist-get status :unstaged)))
                  (magit-fast-mode -1)
                  (should (memq #'magit-insert-staged-changes magit-status-sections-hook))
                  (magit-fast-mode 1))
              (kill-buffer buffer))))
      (delete-directory dir t))))

(defvar eglot--managed-mode)

(ert-deftest nn-c-toolchain-no-writes-on-mode-hooks-and-eglot-guard ()
  (require 'init-c-toolchains)
  (dolist (hook '(c-mode-hook c-ts-mode-hook c++-mode-hook c++-ts-mode-hook simpc-mode-hook))
    (should-not (memq #'my-c-toolchain-update-clangd-db
                      (and (boundp hook) (symbol-value hook)))))
  (should (memq #'my-c-toolchain--eglot-managed-h eglot-managed-mode-hook))
  (let* ((tmp (make-temp-file "nn-clangd-hook-" t))
         (nn-directory (expand-file-name "cache/" tmp))
         (my-c-toolchain--clangd-db-cache (make-hash-table :test #'equal))
         (writes 0)
         (orig-write (symbol-function 'write-region)))
    (unwind-protect
        (cl-letf (((symbol-function 'executable-find)
                   (lambda (cmd &rest _) (concat "/usr/bin/" cmd)))
                  ((symbol-function 'write-region)
                   (lambda (&rest args) (cl-incf writes) (apply orig-write args))))
          ;; Opening a C file must not trigger fallback DB writes.
          (let ((c-file (expand-file-name "main.c" tmp)))
            (with-temp-file c-file (insert "int main(void) { return 0; }\n"))
            (setq writes 0)
            (with-current-buffer (find-file-noselect c-file)
              (unwind-protect
                  (progn
                    (c-mode)
                    (should (= writes 0))
                    ;; Guarded eglot-managed-mode-hook ignores inactive eglot--managed-mode.
                    (let ((eglot--managed-mode nil))
                      (my-c-toolchain--eglot-managed-h))
                    (should (= writes 0))
                    ;; When Eglot manages a C buffer, fallback DB is updated once.
                    (let ((eglot--managed-mode t))
                      (my-c-toolchain--eglot-managed-h)
                      (should (= writes 1))
                      ;; Second hook run is a cache hit with zero writes.
                      (my-c-toolchain--eglot-managed-h)
                      (should (= writes 1))))
                (set-buffer-modified-p nil)
                (kill-buffer (current-buffer)))))
          ;; Non-C/C++ buffers managed by Eglot must not touch the fallback DB.
          (let ((txt-file (expand-file-name "notes.c" tmp)))
            (with-temp-file txt-file (insert "not c mode\n"))
            (setq writes 0)
            (with-current-buffer (find-file-noselect txt-file)
              (unwind-protect
                  (progn
                    (text-mode)
                    (let ((eglot--managed-mode t))
                      (my-c-toolchain--eglot-managed-h))
                    (should (= writes 0)))
                (set-buffer-modified-p nil)
                (kill-buffer (current-buffer))))))
      (delete-directory tmp t))))

(ert-deftest nn-c-toolchain-cache-hit-toolchain-switch-and-recovery ()
  (require 'init-c-toolchains)
  (let* ((tmp (make-temp-file "nn-clangd-cache-" t))
         (nn-directory (expand-file-name "cache/" tmp))
         (my-c-toolchain--clangd-db-cache (make-hash-table :test #'equal))
         (src (expand-file-name "demo.cpp" tmp))
         (reads 0)
         (writes 0)
         (orig-read (symbol-function 'insert-file-contents))
         (orig-write (symbol-function 'write-region)))
    (unwind-protect
        (progn
          (with-temp-file src (insert "int main() { return 0; }\n"))
          (cl-letf (((symbol-function 'executable-find)
                     (lambda (cmd &rest _) (concat "/usr/bin/" cmd)))
                    ((symbol-function 'insert-file-contents)
                     (lambda (&rest args) (cl-incf reads) (apply orig-read args)))
                    ((symbol-function 'write-region)
                     (lambda (&rest args) (cl-incf writes) (apply orig-write args))))
            (with-current-buffer (find-file-noselect src)
              (unwind-protect
                  (progn
                    (c++-mode)
                    (setq reads 0 writes 0)
                    ;; First update creates compile_commands.json.
                    (let* ((dir (my-c-toolchain-update-clangd-db))
                           (db (expand-file-name "compile_commands.json" dir)))
                      (should dir)
                      (should (file-exists-p db))
                      (should (= writes 1))
                      ;; Repeated update hits in-memory cache: 0 reads, 0 writes.
                      (setq reads 0 writes 0)
                      (should (equal dir (my-c-toolchain-update-clangd-db)))
                      (should (= reads 0))
                      (should (= writes 0))
                      ;; Clearing in-memory cache reads disk but skips rewrite when unchanged.
                      (clrhash my-c-toolchain--clangd-db-cache)
                      (setq reads 0 writes 0)
                      (should (equal dir (my-c-toolchain-update-clangd-db)))
                      (should (= reads 1))
                      (should (= writes 0))
                      ;; Switching toolchain immediately updates the DB entry.
                      (setq-local my-c-toolchain 'clang)
                      (setq reads 0 writes 0)
                      (should (equal dir (my-c-toolchain-update-clangd-db)))
                      (should (= writes 1))
                      (let ((parsed (with-temp-buffer
                                      (funcall orig-read db)
                                      (json-parse-buffer :object-type 'plist :array-type 'array))))
                        (should (= 1 (length parsed)))
                        (should (equal "/usr/bin/clang++"
                                       (aref (plist-get (aref parsed 0) :arguments) 0))))
                      ;; Deleting the DB externally triggers clean recovery on next update.
                      (delete-file db)
                      (setq writes 0)
                      (should (equal dir (my-c-toolchain-update-clangd-db)))
                      (should (= writes 1))
                      (should (file-exists-p db))))
                (set-buffer-modified-p nil)
                (kill-buffer (current-buffer))))))
      (delete-directory tmp t))))

(ert-deftest nn-c-toolchain-external-config-precedence-and-single-walk ()
  (require 'init-c-toolchains)
  (let* ((tmp (make-temp-file "nn-clangd-ext-" t))
         (nn-directory (expand-file-name "cache/" tmp))
         (my-c-toolchain--clangd-db-cache (make-hash-table :test #'equal))
         (orig-ldf (symbol-function 'locate-dominating-file))
         (walks 0)
         (proj-calls 0))
    (unwind-protect
        (cl-letf (((symbol-function 'executable-find)
                   (lambda (cmd &rest _) (concat "/usr/bin/" cmd)))
                  ((symbol-function 'locate-dominating-file)
                   (lambda (&rest args) (cl-incf walks) (apply orig-ldf args)))
                  ((symbol-function 'project-current)
                   (lambda (&rest _) (cl-incf proj-calls) nil)))
          (dolist (marker '("compile_commands.json" "compile_flags.txt" ".clangd" "build/compile_commands.json"))
            (let* ((sub (expand-file-name (replace-regexp-in-string "[/.]" "_" marker) tmp))
                   (marker-path (expand-file-name marker sub))
                   (src (expand-file-name "main.c" sub)))
              (make-directory (file-name-directory marker-path) t)
              (with-temp-file marker-path (insert "[]\n"))
              (with-temp-file src (insert "int main(void) { return 0; }\n"))
              (with-current-buffer (find-file-noselect src)
                (unwind-protect
                    (progn
                      (c-mode)
                      (setq walks 0 proj-calls 0)
                      (should-not (my-c-toolchain-update-clangd-db))
                      (should (= walks 1))
                      (should (= proj-calls 1)))
                  (set-buffer-modified-p nil)
                  (kill-buffer (current-buffer)))))))
      (delete-directory tmp t))))

(ert-deftest nn-c-toolchain-entry-cap-and-case-insensitive-dedup ()
  (require 'init-c-toolchains)
  (let* ((tmp (make-temp-file "nn-clangd-cap-" t))
         (nn-directory (expand-file-name "cache/" tmp))
         (my-c-toolchain--clangd-db-cache (make-hash-table :test #'equal))
         (my-c-toolchain-clangd-db-max-entries 3)
         (dir nil))
    (unwind-protect
        (cl-letf (((symbol-function 'executable-find)
                   (lambda (cmd &rest _) (concat "/usr/bin/" cmd))))
          (dotimes (i 5)
            (let ((src (expand-file-name (format "f%d.c" i) tmp)))
              (with-temp-file src (insert "int x;\n"))
              (with-current-buffer (find-file-noselect src)
                (unwind-protect
                    (progn
                      (c-mode)
                      (setq dir (my-c-toolchain-update-clangd-db)))
                  (set-buffer-modified-p nil)
                  (kill-buffer (current-buffer))))))
          (let* ((db (expand-file-name "compile_commands.json" dir))
                 (entries (with-temp-buffer
                            (insert-file-contents db)
                            (append (json-parse-buffer :object-type 'plist :array-type 'array) nil)))
                 (files (mapcar (lambda (e) (file-name-nondirectory (plist-get e :file))) entries)))
            ;; Bounded to 3 most recent entries: f4.c, f3.c, f2.c.
            (should (= 3 (length entries)))
            (should (equal '("f4.c" "f3.c" "f2.c") files))
            ;; Re-updating evicted f0.c misses cache and re-adds it at the front.
            (let ((evicted-src (expand-file-name "f0.c" tmp)))
              (with-current-buffer (find-file-noselect evicted-src)
                (unwind-protect
                    (progn
                      (c-mode)
                      (should (equal dir (my-c-toolchain-update-clangd-db))))
                  (set-buffer-modified-p nil)
                  (kill-buffer (current-buffer)))))
            (let* ((after (with-temp-buffer
                            (insert-file-contents db)
                            (append (json-parse-buffer :object-type 'plist :array-type 'array) nil)))
                   (after-files (mapcar (lambda (e) (file-name-nondirectory (plist-get e :file))) after)))
              (should (= 3 (length after)))
              (should (equal '("f0.c" "f4.c" "f3.c") after-files)))
            ;; Case-insensitive :file replacement keeps a single entry for the same path.
            (let ((mixed-entry (list :directory (file-name-as-directory tmp)
                                     :file (upcase (expand-file-name "f0.c" tmp))
                                     :arguments (vector "/usr/bin/clang" "-std=c17" "-Wall" "-Wextra"
                                                        "-c" (upcase (expand-file-name "f0.c" tmp))))))
              (with-temp-file db
                (insert (json-serialize (vector mixed-entry))))
              (clrhash my-c-toolchain--clangd-db-cache)
              (with-current-buffer (find-file-noselect (expand-file-name "f0.c" tmp))
                (unwind-protect
                    (progn
                      (c-mode)
                      (should (equal dir (my-c-toolchain-update-clangd-db))))
                  (set-buffer-modified-p nil)
                  (kill-buffer (current-buffer))))
              (let ((deduped (with-temp-buffer
                               (insert-file-contents db)
                               (append (json-parse-buffer :object-type 'plist :array-type 'array) nil))))
                (should (= 1 (length deduped)))))))
      (delete-directory tmp t))))

(provide 'upstream-features-tests)
;;; upstream-features-tests.el ends here
