;;; init-environment.el --- Executable lookup and shell environment -*- lexical-binding: t; -*-

(require 'cl-lib)

(defgroup nn-environment nil
  "Shell environment and executable lookup."
  :group 'environment)

(defcustom nn-w32-bash nil
  "Windows Bash executable, or nil to detect MSYS2/Bash automatically."
  :type '(choice (const :tag "Auto detect" nil) file)
  :group 'nn-environment)

(defcustom nn-first-dir-PATH nil
  "Optional directory placed before other executable search directories."
  :type '(choice (const :tag "None" nil) directory)
  :group 'nn-environment)

(defvar nn-executable-find-cache (make-hash-table :test #'equal))
(defvar nn-executable-find-context nil)
(defconst nn-executable-find-cache-limit 256)

(defun nn-executable-find-cache-clear ()
  "Forget cached executable locations."
  (interactive)
  (clrhash nn-executable-find-cache)
  (setq nn-executable-find-context nil))

(defun nn-executable-find-cached (original command &optional remote)
  "Cache successful local ORIGINAL lookups of COMMAND; bypass REMOTE.
Misses are never cached.  Recheck cached files and invalidate on search
path changes, including the current directory when exec-path is relative."
  (if (or remote (file-name-directory command))
      (funcall original command remote)
    (let* ((relative (cl-some (lambda (dir)
                               (or (null dir) (not (file-name-absolute-p dir))))
                             exec-path))
           (context (list exec-path exec-suffixes (getenv "PATH")
                          (and relative default-directory))))
      (unless (equal context nn-executable-find-context)
        (clrhash nn-executable-find-cache)
        ;; Copy mutable lists so in-place changes also invalidate the cache.
        (setq nn-executable-find-context (copy-tree context)))
      (let ((cached (gethash command nn-executable-find-cache)))
        (if (and cached (file-executable-p cached))
            cached
          (remhash command nn-executable-find-cache)
          (when-let* ((found (funcall original command remote)))
            (when (>= (hash-table-count nn-executable-find-cache)
                      nn-executable-find-cache-limit)
              (clrhash nn-executable-find-cache))
            (puthash command found nn-executable-find-cache)))))))

(defun nn-environment-initialize ()
  "Apply shell preferences after loading custom.el, without duplicating PATH."
  (setenv "TERM" "xterm-256color")
  (when (eq system-type 'windows-nt)
    (setenv "GIT_TERMINAL_PROMPT" "0")
    (setenv "GIT_ASK_YESNO" "false")
    (setenv "GIT_PAGER" "cat")
    (setenv "GIT_ASKPASS" "git-gui--askpass")
    (unless (getenv-internal "HOME")
      (when-let* ((profile (getenv "USERPROFILE")))
        (setenv "HOME" profile)
        (setq abbreviated-home-dir nil))))
  (let* ((bash (when (eq system-type 'windows-nt)
                 (or nn-w32-bash
                     (let ((msys "C:/msys64/usr/bin/bash.exe"))
                       (and (file-executable-p msys) msys))
                     (executable-find "bash.exe"))))
         (dirs (delq nil (list nn-first-dir-PATH
                              (and bash (file-name-directory bash))))))
    ;; Reverse so the explicitly preferred directory wins over Bash's tools.
    (dolist (dir (reverse dirs))
      (let* ((dir (directory-file-name (expand-file-name dir)))
             (same (if (eq system-type 'windows-nt) #'string-equal-ignore-case #'equal))
             (paths (split-string (or (getenv "PATH") "") path-separator t)))
        (setq exec-path (cons dir (cl-remove dir exec-path :test same)))
        (setenv "PATH" (mapconcat #'identity
                                  (cons dir (cl-remove dir paths :test same))
                                  path-separator))))
    (when bash
      (setq shell-file-name bash)
      (setenv "MSYSTEM" "UCRT64")
      (setenv "SHELL" bash)))
  (nn-executable-find-cache-clear))

(advice-add 'executable-find :around #'nn-executable-find-cached)
(nn-environment-initialize)

(provide 'init-environment)
;;; init-environment.el ends here
