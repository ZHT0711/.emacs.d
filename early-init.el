;;; -*- lexical-binding: t -*-

;; https://debbugs.gnu.org/cgi/bugreport.cgi?bug=81506
;; (setq w32-ime-preedit t)

;; Allow more allocation during startup, then restore normal GC limits.
(setq gc-cons-threshold (* 128 1024 1024)
      gc-cons-percentage 0.6)

(defun my-restore-gc-settings ()
  "Restore garbage collection limits for interactive editing."
  (setq gc-cons-threshold (* 32 1024 1024)
        gc-cons-percentage 0.1))

(add-hook 'emacs-startup-hook #'my-restore-gc-settings 100)

(defun nn-restore-startup-display (&rest _)
  "Restore message output and redisplay after startup or on early warnings."
  (setq inhibit-redisplay nil
        inhibit-message nil)
  (advice-remove 'display-warning #'nn-restore-startup-display))

(advice-add 'display-warning :before #'nn-restore-startup-display)
(add-hook 'after-init-hook #'nn-restore-startup-display -100)

(use-package emacs
  :ensure nil
  :hook (window-setup . nn-restore-startup-display)
  :init
  (set-default-toplevel-value 'lexical-binding t)

  (setq idle-update-delay 1.0
        inhibit-message t
        inhibit-redisplay t
        tool-bar-mode -1
        menu-bar-mode -1
        scroll-bar-mode -1
        default-frame-alist
        '((menu-bar-lines . 0)
          (tool-bar-lines . 0)
          (horizontal-scroll-bars)
          (vertical-scroll-bars)
          (fullscreen . maximized)))

  (let ((default-file-name-handler-alist file-name-handler-alist)
        (default-load-file-rep-suffixes load-file-rep-suffixes))
    ;; Keep dynamic modules discoverable (.dll on Windows).
    (setq file-name-handler-alist nil
          load-suffixes (append '(".elc" ".el")
                               (when module-file-suffix
                                 (list module-file-suffix)))
          load-file-rep-suffixes '(""))
    (add-hook 'emacs-startup-hook
              (lambda ()
                (setq file-name-handler-alist default-file-name-handler-alist
                      load-file-rep-suffixes default-load-file-rep-suffixes))
              101))

  (when (boundp 'load-path-filter-function)
    (setq load-path-filter-function #'load-path-filter-cache-directory-files))

  (when (boundp 'w32-get-true-file-attributes)
    (setq w32-get-true-file-attributes nil
          w32-pipe-read-delay 0
          w32-pipe-buffer-size (* 64 1024)))
  :custom
  (user-lisp-auto-scrape nil)
  (native-comp-jit-compilation nil)
  (load-prefer-newer t)
  (redisplay-skip-fontification-on-input t)
  (read-process-output-max (* 64 1024))
  (process-adaptive-read-buffering nil)
  (command-line-x-option-alist nil)
  (select-active-regions 'only)
  (redisplay-skip-fontification-on-input t)
  (fast-but-imprecise-scrolling t)
  (ring-bell-function #'ignore)
  (use-short-answers t)
  (use-dialog-box nil)
  (use-file-dialog nil)
  (inhibit-compacting-font-caches t)
  (inhibit-startup-screen t)
  (inhibit-startup-echo-area-message user-login-name)
  (frame-resize-pixelwise t)
  (frame-inhibit-implied-resize t)
  (frame-title-format
   '(:eval (concat
            (if (and buffer-file-name (buffer-modified-p)) "● " "")
            (buffer-name)))))

(use-package package
  :ensure nil
  :custom
  (package-quickstart t)
  (package-quickstart-file (expand-file-name "package-quickstart.el" package-user-dir))
  (package-enable-at-startup t)
  (package-install-upgrade-built-in nil)
  ;; Verify GPG signatures for signed GNU/NonGNU ELPA archives while allowing unsigned MELPA packages.
  ;; Requires `gpg' in PATH (or `epg-gpg-program'); install `gnu-elpa-keyring-update' on older keyrings.
  (package-check-signature 'allow-unsigned)
  (package-archives
   '(("melpa-cn" . "https://mirrors.tuna.tsinghua.edu.cn/elpa/melpa/")
     ("gnu-cn"   . "https://mirrors.tuna.tsinghua.edu.cn/elpa/gnu/")
     ("nongnu-cn" . "https://mirrors.tuna.tsinghua.edu.cn/elpa/nongnu/"))))

(use-package use-package
  :ensure nil
  :custom
  (use-package-always-ensure t)
  (use-package-always-defer t)
  (use-package-expand-minimally t))

;; Shell preferences must exist before package activation and init.el.
(load (expand-file-name "user-lisp/init-environment.el" user-emacs-directory)
      nil t)
