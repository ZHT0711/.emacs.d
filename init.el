;;; -*- lexical-binding: t -*-
(set-default-coding-systems 'utf-8-unix)
(set-locale-environment "en_US.UTF-8")
(set-charset-priority 'unicode)
(if (eq system-type 'windows-nt)
    (progn
      (set-clipboard-coding-system 'utf-16-le)
      (setq default-process-coding-system `(utf-8-dos . ,locale-coding-system)
            process-coding-system-alist
            '(("[pP][lL][iI][nN][kK]" utf-8-dos . gbk-dos)
              ("[cC][mM][dD][pP][rR][oO][xX][yY]" utf-8-dos . gbk-dos))))
  (set-clipboard-coding-system 'utf-8-unix)
  (setq default-process-coding-system '(utf-8-unix . utf-8-unix)))

(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(let ((file-name-handler-alist nil))
  ;; Local modules live under user-lisp/ (and bundled packages under
  ;; user-lisp/package/*); make sure they are on `load-path' before the
  ;; requires below run (fresh clones have no other injection point).
  (add-to-list 'load-path (expand-file-name "user-lisp" user-emacs-directory))
  (add-to-list 'load-path (expand-file-name "user-lisp/lang" user-emacs-directory))
  (dolist (subdir (directory-files
                   (expand-file-name "user-lisp/package" user-emacs-directory)
                   t "\\`[^.]"))
    (add-to-list 'load-path subdir))
  (require 'init-theme)
  (require 'init-def)
  (load custom-file 'noerror)
  (when (fboundp 'nn-environment-initialize)
    (nn-environment-initialize))
  (when (display-graphic-p)
    (require 'init-font))
  (require 'init-base)
  (require 'init-advanced)
  (require 'init-display)
  (require 'init-editor)
  (require 'init-lang)
  (require 'init-compile)
  (require 'init-debug)
  (require 'init-diagnostics)
  (require 'init-completion)
  (require 'init-navigation)
  (require 'init-imenu)
  (require 'init-vc)
  (require 'init-www)
  (require 'init-utils)
  (require 'init-mode-line)
  (require 'init-terminal)
  (require 'init-keybind)
  (require 'init-oj-assistant)
  (require 'init-rime)
  (require 'init-word-move)
  (require 'init-context-menu)
  (require 'init-home)
  (require 'init-doctor)
  (nn-check-emacs-version)
  (condition-case err
      (require 'init-local)
    (error
     (if (fboundp 'nn-restore-startup-display)
         (nn-restore-startup-display)
       (setq inhibit-redisplay nil
             inhibit-message nil))
     (display-warning
      'init-local
      (format "Failed to load user-lisp/init-local.el: %s"
              (error-message-string err))
      :error))))
