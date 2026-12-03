;;; -*- lexical-binding: t -*-
(use-package vc
  :ensure nil
  :custom
  (vc-follow-symlinks t)
  (vc-handled-backends '(Git))
  (vc-ignored-dir-regexp (format "%s\\|%s" locate-dominating-stop-dir-regexp "[/\\\\]node_modules")))

(use-package vc-dir
  :ensure nil
  :bind
  (:map vc-dir-mode-map
   ("RET" . vc-diff)
   ("c" . vc-next-action)
   ("f" . vc-pull))
  :hook (vc-dir-refresh . my-vc-dir-hide-dirs)
  :config
  (defun my-vc-dir-hide-dirs ()
    (when (and (boundp 'vc-ewoc) vc-ewoc)
      (ewoc-filter vc-ewoc (lambda (i) (not (vc-dir-fileinfo->directory i)))))))

(use-package diff-mode
  :ensure nil
  :hook (diff-mode . outline-minor-mode)
  :custom
  (diff-refine nil)
  (diff-default-read-only t)
  (diff-advance-after-apply-hunk t)
  (diff-update-on-the-fly t)
  (diff-font-lock-syntax 'hunk-also)
  (diff-font-lock-prettify nil))

(use-package ediff
  :ensure nil
  :hook
  (ediff-quit . tab-bar-history-back)
  (ediff-prepare-buffer . outline-show-all)
  (ediff-before-setup . my-ediff-save-wconf-h)
  ((ediff-quit ediff-suspend) . my-ediff-restore-wconf-h)
  :custom
  (ediff-diff-options "-w")
  (ediff-window-setup-function #'ediff-setup-windows-plain)
  (ediff-split-window-function #'split-window-horizontally)
  (ediff-merge-split-window-function #'split-window-horizontally)
  :config
  (defvar my--ediff-saved-wconf nil)
  ;; Restore window config after quitting ediff
  (defun my-ediff-save-wconf-h ()
    (setq my--ediff-saved-wconf (current-window-configuration)))

  (defun my-ediff-restore-wconf-h ()
    (when (window-configuration-p my--ediff-saved-wconf)
      (set-window-configuration my--ediff-saved-wconf))))

(use-package smerge-mode
  :ensure nil
  :hook (find-file . my-init-smerge-mode-h)
  :config
  (defun my-init-smerge-mode-h ()
    (save-excursion
      (goto-char (point-min))
      (when (re-search-forward "^<<<<<<< " nil t) (smerge-mode 1)))))

(use-package transient
  :ensure nil
  :custom
  (transient-history-file (concat nn-directory "transient/history.el"))
  (transient-levels-file (concat nn-directory "transient/levels.el"))
  (transient-values-file (concat nn-directory "transient/values.el")))

(use-package magit
  :bind
  (("C-c g l" . magit-log-buffer-file)
   :map magit-status-mode-map
   ("<return>" . my-magit-fast-diff))
  :hook
  (git-commit-setup . (lambda () (setq fill-column git-commit-summary-max-length)))
  ;; HACK: See magit/magit#5320: large/long status buffers can change the
  ;;   behavior of motions and TAB in obscure ways.
  ;; REVIEW: REmove when magit/magit#5320 is addressed.
  (magit-status-mode . (lambda () (setq long-line-threshold nil)))
  (magit-process-mode . goto-address-mode)
  (magit-diff-visit-file . my-magit-reveal-point-if-invisible-h)
  :custom
  (git-commit-major-mode 'git-commit-elisp-text-mode)
  (magit-commit-show-diff nil)
  (magit-commit-ask-to-stage nil)
  (magit-auto-revert-mode nil)
  (magit-process-connection-type nil)
  (magit-log-section-commit-count 5)
  (magit-refresh-verbose nil)
  (magit-refresh-status-buffer nil)
  (magit-revision-insert-related-refs nil)
  (magit-save-repository-buffers nil)
  (magit-uniquify-buffer-names nil)
  (magit-no-confirm '(stage-all-changes unstage-all-changes))
  (magit-run-hooks-from-githooks (not (eq system-type 'windows-nt)))
  (magit-status-sections-hook
   '(magit-insert-status-headers
     magit-insert-untracked-files
     magit-insert-unstaged-changes
     magit-insert-staged-changes
     magit-insert-recent-commits))
  :config
  (defun my-magit-reveal-point-if-invisible-h ()
    "Reveal the point if in an invisible region."
    (if (derived-mode-p 'org-mode)
        (org-reveal '(4))
      (require 'reveal)
      (reveal-post-command)))

  (defun my-magit-fast-diff ()
    (interactive)
    (when-let* ((file (magit-file-at-point)))
      (magit-diff-dwim nil `(,file)))))

(use-package magit-fast
  :vc (:url "https://github.com/zHaOdANiuu/magit-fast" :rev :newest)
  :after magit
  :demand t
  :config
  ;; The package's line-based parser cannot preserve quoted/non-ASCII paths.
  ;; NUL records keep filenames exact and one status call serves all sections.
  (defun nn-magit-fast-porcelain-parse ()
    "Parse Git status once, preserving spaces, tabs and Unicode filenames."
    (let (untracked staged unstaged)
      (dolist (record (split-string
                       (magit-git-output "status" "--porcelain=v1" "-z" "--no-renames")
                       "\0" t))
        (when (> (length record) 3)
          (let ((x (aref record 0)) (y (aref record 1))
                (file (substring record 3)))
            (if (and (eq x ??) (eq y ??))
                (push (cons "??" file) untracked)
              (unless (memq x '(?\s ??))
                (push (cons (char-to-string x) file) staged))
              (unless (eq y ?\s)
                (push (cons (char-to-string y) file) unstaged))))))
      (list :untracked (nreverse untracked)
            :staged (nreverse staged) :unstaged (nreverse unstaged))))
  (advice-add 'magit-fast--porcelain-parse :override #'nn-magit-fast-porcelain-parse)
  (make-variable-buffer-local 'magit-fast--porcelain-cache)
  (defun nn-magit-fast-before-refresh (&rest _)
    "Drop cached status before refreshing this buffer, including direct refresh."
    (when magit-fast-mode (magit-fast--porcelain-invalidate)))
  (advice-add 'magit-refresh-buffer :before #'nn-magit-fast-before-refresh)
  (magit-fast-mode 1))

(provide 'init-vc)
