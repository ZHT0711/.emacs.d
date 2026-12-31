;;; compile-tests.el --- Offline unit tests for init-compile -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

;; Stub quickrun and disable package installation so init-compile loads offline.
(defvar use-package-ensure-function)
(unless (featurep 'quickrun)
  (defun quickrun-add-command (&rest _) nil)
  (provide 'quickrun))

(let ((use-package-ensure-function #'ignore))
  (require 'init-compile))

(defmacro nn-compile-test--count-walks (counter &rest body)
  "Evaluate BODY while counting `locate-dominating-file' calls in COUNTER."
  (declare (indent 1))
  `(let ((,counter 0)
         (orig-ldf (symbol-function 'locate-dominating-file)))
     (cl-letf (((symbol-function 'locate-dominating-file)
                (lambda (&rest args)
                  (cl-incf ,counter)
                  (apply orig-ldf args))))
       ,@body)))

(ert-deftest nn-compile-go-commands-and-single-walk ()
  (let ((tmp (make-temp-file "nn-compile-go-" t)))
    (unwind-protect
        (progn
          ;; go.mod project
          (let* ((mod-dir (expand-file-name "modproj" tmp))
                 (sub-dir (expand-file-name "cmd/app" mod-dir))
                 (go-file (expand-file-name "main.go" sub-dir)))
            (make-directory sub-dir t)
            (with-temp-file (expand-file-name "go.mod" mod-dir) (insert "module example.com/app\n"))
            (with-temp-file go-file (insert "package main\n"))
            (with-temp-buffer
              (setq buffer-file-name go-file
                    default-directory (file-name-as-directory sub-dir))
              (nn-compile-test--count-walks walks
                (should (equal (format "cd %s && go build ./..." (my-compile--shq mod-dir))
                               (my-compile-go-command)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "cd %s && go run ." (my-compile--shq mod-dir))
                               (my-compile-go-run-command)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "cd %s && go test ./..." (my-compile--shq mod-dir))
                               (my-compile-go-test-command)))
                (should (= walks 1)))))
          ;; go.work-only workspace
          (let* ((work-dir (expand-file-name "workproj" tmp))
                 (go-file (expand-file-name "main.go" work-dir)))
            (make-directory work-dir t)
            (with-temp-file (expand-file-name "go.work" work-dir) (insert "go 1.22\n"))
            (with-temp-file go-file (insert "package main\n"))
            (with-temp-buffer
              (setq buffer-file-name go-file
                    default-directory (file-name-as-directory work-dir))
              (nn-compile-test--count-walks walks
                (should (equal (format "cd %s && go build ./..." (my-compile--shq work-dir))
                               (my-compile-go-command)))
                (should (= walks 1)))))
          ;; Standalone Go file
          (let* ((solo-dir (expand-file-name "solo" tmp))
                 (go-file (expand-file-name "script.go" solo-dir)))
            (make-directory solo-dir t)
            (with-temp-file go-file (insert "package main\n"))
            (with-temp-buffer
              (setq buffer-file-name go-file
                    default-directory (file-name-as-directory solo-dir))
              (nn-compile-test--count-walks walks
                (should (equal (format "go build %s" (my-compile--shq go-file))
                               (my-compile-go-command)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "go run %s" (my-compile--shq go-file))
                               (my-compile-go-run-command)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "go vet %s" (my-compile--shq go-file))
                               (my-compile-go-test-command)))
                (should (= walks 1))))))
      (delete-directory tmp t))))

(ert-deftest nn-compile-c-cmake-makefile-standalone-and-walks ()
  (let ((tmp (make-temp-file "nn-compile-c-" t)))
    (unwind-protect
        (progn
          ;; CMake project with existing build directory (1 walk each)
          (let* ((cm-dir (expand-file-name "cmakeproj" tmp))
                 (build-dir (expand-file-name "build" cm-dir))
                 (src (expand-file-name "main.cpp" cm-dir)))
            (make-directory build-dir t)
            (with-temp-file (expand-file-name "CMakeLists.txt" cm-dir) (insert "project(demo)\n"))
            (with-temp-file src (insert "int main() { return 0; }\n"))
            (with-temp-buffer
              (setq buffer-file-name src
                    default-directory (file-name-as-directory cm-dir))
              (c++-mode)
              (nn-compile-test--count-walks walks
                (should (equal (format "cmake --build %s -j" (my-compile--shq build-dir))
                               (my-compile-c-command)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "cmake --build %s -j && %s"
                                       (my-compile--shq build-dir)
                                       (my-compile--shq (my-compile-c-exe build-dir "main")))
                               (my-compile-c-run-command)))
                (should (= walks 1)))))
          ;; Makefile project with lowercase "makefile" (2 walks each: CMakeLists.txt + Make)
          (let* ((mk-dir (expand-file-name "makeproj" tmp))
                 (src (expand-file-name "app.c" mk-dir)))
            (make-directory mk-dir t)
            (with-temp-file (expand-file-name "makefile" mk-dir) (insert "all:\n"))
            (with-temp-file src (insert "int main(void) { return 0; }\n"))
            (with-temp-buffer
              (setq buffer-file-name src
                    default-directory (file-name-as-directory mk-dir))
              (c-mode)
              (nn-compile-test--count-walks walks
                (should (equal (format "make -C %s" (my-compile--shq mk-dir))
                               (my-compile-c-command)))
                (should (= walks 2)))
              (nn-compile-test--count-walks walks
                (should (equal (format "make -C %s && %s"
                                       (my-compile--shq mk-dir)
                                       (my-compile--shq (my-compile-c-exe mk-dir "app")))
                               (my-compile-c-run-command)))
                (should (= walks 2)))))
          ;; Standalone C and C++ files (2 walks each)
          (let* ((solo-dir (expand-file-name "solo" tmp))
                 (c-src (expand-file-name "hello.c" solo-dir))
                 (cpp-src (expand-file-name "hello.cpp" solo-dir)))
            (make-directory solo-dir t)
            (with-temp-file c-src (insert "int main(void) { return 0; }\n"))
            (with-temp-file cpp-src (insert "int main() { return 0; }\n"))
            (with-temp-buffer
              (setq buffer-file-name c-src
                    default-directory (file-name-as-directory solo-dir))
              (c-mode)
              (setq-local my-c-toolchain 'gcc)
              (let ((expected-c (format "gcc -std=c17 -Wall -Wextra -g -O0 -o %s %s -lm"
                                        (my-compile--shq (file-name-nondirectory (my-compile-c-single-exe)))
                                        (my-compile--shq "hello.c"))))
                (nn-compile-test--count-walks walks
                  (should (equal expected-c (my-compile-c-command)))
                  (should (= walks 2)))
                (nn-compile-test--count-walks walks
                  (should (equal (format "%s && %s"
                                         expected-c
                                         (my-compile--shq
                                          (concat "./" (file-name-nondirectory (my-compile-c-single-exe)))))
                                 (my-compile-c-run-command)))
                  (should (= walks 2)))))
            (with-temp-buffer
              (setq buffer-file-name cpp-src
                    default-directory (file-name-as-directory solo-dir))
              (c++-mode)
              (setq-local my-c-toolchain 'clang)
              (let ((expected-cpp (format "clang++ -std=c++20 -Wall -Wextra -g -O0 -o %s %s"
                                          (my-compile--shq (file-name-nondirectory (my-compile-c-single-exe)))
                                          (my-compile--shq "hello.cpp"))))
                (nn-compile-test--count-walks walks
                  (should (equal expected-cpp (my-compile-c-command)))
                  (should (= walks 2)))))))
      (delete-directory tmp t))))

(ert-deftest nn-compile-python-bin-precedence-and-single-walk ()
  (let* ((tmp (make-temp-file "nn-compile-py-" t))
         (orig-venv (getenv "VIRTUAL_ENV")))
    (unwind-protect
        (progn
          ;; Local .venv takes precedence over VIRTUAL_ENV with 1 upward walk.
          (let* ((proj (expand-file-name "proj" tmp))
                 (env-dir (expand-file-name "extenv" tmp))
                 (local-py (expand-file-name "bin/python" proj))
                 (env-py (expand-file-name "bin/python" env-dir))
                 (script (expand-file-name "app.py" proj)))
            (make-directory (expand-file-name ".venv" proj) t)
            (make-directory (file-name-directory local-py) t)
            (make-directory (file-name-directory env-py) t)
            (with-temp-file local-py (insert "#!/bin/sh\n"))
            (with-temp-file env-py (insert "#!/bin/sh\n"))
            (with-temp-file script (insert "print(1)\n"))
            (setenv "VIRTUAL_ENV" env-dir)
            (with-temp-buffer
              (setq buffer-file-name script
                    default-directory (file-name-as-directory proj))
              (nn-compile-test--count-walks walks
                (should (equal local-py (my-compile-python-bin)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "%s -m py_compile %s"
                                       (my-compile--shq local-py)
                                       (my-compile--shq script))
                               (my-compile-python-command)))
                (should (= walks 1)))))
          ;; VIRTUAL_ENV fallback when no local .venv exists (1 walk).
          (let* ((no-venv (expand-file-name "novenv" tmp))
                 (env-dir (expand-file-name "extenv2" tmp))
                 (env-py (expand-file-name "bin/python" env-dir))
                 (script (expand-file-name "app.py" no-venv)))
            (make-directory no-venv t)
            (make-directory (file-name-directory env-py) t)
            (with-temp-file env-py (insert "#!/bin/sh\n"))
            (with-temp-file script (insert "print(1)\n"))
            (setenv "VIRTUAL_ENV" env-dir)
            (with-temp-buffer
              (setq buffer-file-name script
                    default-directory (file-name-as-directory no-venv))
              (nn-compile-test--count-walks walks
                (should (equal env-py (my-compile-python-bin)))
                (should (= walks 1)))))
          ;; Bare "python" fallback when neither exists (1 walk).
          (let* ((bare (expand-file-name "bare" tmp))
                 (script (expand-file-name "app.py" bare)))
            (make-directory bare t)
            (with-temp-file script (insert "print(1)\n"))
            (setenv "VIRTUAL_ENV" nil)
            (with-temp-buffer
              (setq buffer-file-name script
                    default-directory (file-name-as-directory bare))
              (nn-compile-test--count-walks walks
                (should (equal "python" (my-compile-python-bin)))
                (should (= walks 1)))
              (nn-compile-test--count-walks walks
                (should (equal (format "%s -m pytest" (my-compile--shq "python"))
                               (my-compile-python-test-command)))
                (should (= walks 1))))))
      (setenv "VIRTUAL_ENV" orig-venv)
      (delete-directory tmp t))))

(ert-deftest nn-compile-tramp-remote-paths-zero-walks ()
  (cl-letf (((symbol-function 'file-remote-p)
             (lambda (file &rest _)
               (when (and (stringp file) (string-prefix-p "/ssh:" file))
                 "/ssh:host:"))))
    ;; Remote C buffer via buffer-file-name
    (with-temp-buffer
      (setq buffer-file-name "/ssh:host:/srv/app/main.c"
            default-directory "/ssh:host:/srv/app/")
      (c-mode)
      (setq-local compile-command "original-cmd")
      (nn-compile-test--count-walks walks
        (should-not (my-compile--up "CMakeLists.txt"))
        (should-not (my-compile--up-any '("Makefile" "makefile")))
        (my-compile-set-command-h)
        (should (= walks 0))
        (should (equal "original-cmd" compile-command))))
    ;; Remote non-file buffer falling back to default-directory
    (with-temp-buffer
      (setq buffer-file-name nil
            default-directory "/ssh:host:/srv/app/")
      (python-mode)
      (setq-local compile-command "keep-me")
      (nn-compile-test--count-walks walks
        (should-not (my-compile--up ".venv"))
        (should-not (my-compile--up-any '("go.mod" "go.work")))
        (my-compile-set-command-h)
        (should (= walks 0))
        (should (equal "keep-me" compile-command))))))

(provide 'compile-tests)
;;; compile-tests.el ends here
