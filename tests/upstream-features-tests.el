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

(provide 'upstream-features-tests)
;;; upstream-features-tests.el ends here
