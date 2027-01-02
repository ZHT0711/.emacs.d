;;; -*- lexical-binding: t -*-
;; Upstream (zHaOdANiuu) defines user-lisp-directory in its own environment but
;; never in this repo; this fork has not synced that, so fall back to the
;; conventional location here.  Trailing slash matters: init-home concatenates
;; it with "logo.png".
(unless (boundp 'user-lisp-directory)
  (defvar user-lisp-directory
    (file-name-as-directory
     (expand-file-name "user-lisp" user-emacs-directory))))
(require 'recentf)
(require 'bookmark)

(declare-function evil-define-key* "evil-core" (state keymap key def &rest bindings))
(declare-function evil-normalize-keymaps "evil-core" (&optional state))

(defconst nn-home-buffer-name "*HOME*")
(defconst nn-home-content-width 64
  "Target maximum content width in columns for `*HOME*' entries.")
(defconst nn-home-expanded-indicator "[-]"
  "Terminal-safe indicator for an expanded `*HOME*' section.")
(defconst nn-home-collapsed-indicator "[+]"
  "Terminal-safe indicator for a collapsed `*HOME*' section.")
(defvar nn-home-logo nil
  "Dashboard logo, created only on first graphical render.")

(defun nn-home-init-string ()
  "Return current package count and measured initialization time."
  (propertize
   (format "%d packages loaded in %s"
           (length package-activated-list) (emacs-init-time))
   'face '(:inherit font-lock-type-face :height 0.8)))

(defvar-keymap nn-home-keymap
  "q" #'quit-window
  "n" #'nn-home-next-line
  "p" #'nn-home-previous-line
  "g" #'nn-home-refresh
  "<up>" #'nn-home-previous-line
  "<down>" #'nn-home-next-line
  "RET" #'nn-home-return-action
  "<return>" #'nn-home-return-action)

(defun nn-home--setup-evil-keybindings ()
  "Bind `*HOME*' dashboard keys in Evil Normal and Motion states."
  (when (fboundp 'evil-define-key*)
    (evil-define-key* '(normal motion) nn-home-keymap
      "q" #'quit-window
      "n" #'nn-home-next-line
      "p" #'nn-home-previous-line
      "j" #'nn-home-next-line
      "k" #'nn-home-previous-line
      "g" #'nn-home-refresh
      (kbd "<up>") #'nn-home-previous-line
      (kbd "<down>") #'nn-home-next-line
      (kbd "RET") #'nn-home-return-action
      (kbd "<return>") #'nn-home-return-action)
    (when-let* ((buf (get-buffer nn-home-buffer-name)))
      (with-current-buffer buf
        (when (fboundp 'evil-normalize-keymaps)
          (evil-normalize-keymaps))))))

(with-eval-after-load 'evil
  (nn-home--setup-evil-keybindings))

(define-derived-mode nn-home-mode special-mode "HOME"
  "Major mode for the `*HOME*' startup dashboard."
  (setq-local header-line-format nil
              mode-line-format nil
              display-line-numbers-mode nil
              revert-buffer-function (lambda (&rest _) (nn-home-refresh)))
  (use-local-map nn-home-keymap))

(defun nn-home-group-range (group-name)
  (save-excursion
    (forward-line 1)
    (let ((start (point)))
      (while (and (not (eobp))
                  (equal (get-text-property (point) 'nn-group-member)
                         group-name))
        (forward-line 1))
      (cons start (point)))))

(defun nn-home--update-group-header (group-name open-p)
  "Rewrite the current header line for GROUP-NAME to reflect OPEN-P."
  (let* ((bol (line-beginning-position))
         (eol (line-end-position))
         (indicator (if open-p
                        nn-home-expanded-indicator
                      nn-home-collapsed-indicator))
         (text (format "%s %s" indicator group-name)))
    (save-excursion
      (goto-char bol)
      (delete-region bol eol)
      (insert text)
      (add-text-properties
       bol (line-end-position)
       `(nn-group-header t nn-group-name ,group-name
         nn-group-open ,open-p
         face (:inherit font-lock-keyword-face))))
    (goto-char bol)))

(defun nn-home-expand-group (group-name)
  (let ((inhibit-read-only t)
        (range (nn-home-group-range group-name)))
    (mapc #'delete-overlay (overlays-in (car range) (cdr range)))
    (nn-home--update-group-header group-name t)))

(defun nn-home-collapse-group (group-name)
  (let* ((inhibit-read-only t)
         (range (nn-home-group-range group-name))
         (overlay (make-overlay (car range) (cdr range))))
    (overlay-put overlay 'invisible t)
    (overlay-put overlay 'nn-group-overlay t)
    (overlay-put overlay 'nn-group-name group-name)
    (nn-home--update-group-header group-name nil)))

(defun nn-home-toggle-group ()
  (let ((group-name (get-text-property (point) 'nn-group-name)))
    (if (get-text-property (point) 'nn-group-open)
        (nn-home-collapse-group group-name)
      (nn-home-expand-group group-name))))

(defun nn-home-return-action ()
  (interactive)
  (let ((item (get-text-property (point) 'nn-item-data)))
    (cond
     ((get-text-property (point) 'nn-group-header)
      (nn-home-toggle-group))
     (item
      (funcall (get-text-property (point) 'nn-item-action) item)))))

(defun nn-home--entry-p ()
  (and (not (invisible-p (point)))
       (or (get-text-property (point) 'nn-group-header)
           (get-text-property (point) 'nn-item-data))))

(defun nn-home--move-to-entry (direction)
  (let ((origin (point)))
    (when (or (> direction 0)
              (> (line-beginning-position) (point-min)))
      (forward-line direction)
      (while (and (not (nn-home--entry-p))
                  (if (> direction 0)
                      (not (eobp))
                    (> (point) (point-min))))
        (forward-line direction))
      (if (nn-home--entry-p)
          (skip-chars-forward " \t" (line-end-position))
        (goto-char origin)))))

(defun nn-home-next-line ()
  (interactive)
  (nn-home--move-to-entry 1))

(defun nn-home-previous-line ()
  (interactive)
  (nn-home--move-to-entry -1))

(defun nn-home--window-inner-width (win)
  "Return the available inner column width of WIN excluding margins."
  (let ((margins (window-margins win)))
    (+ (window-body-width win)
       (or (car margins) 0)
       (or (cdr margins) 0))))

(defun nn-home--available-width ()
  "Return item truncation width based on the `*HOME*' window width."
  (let* ((win (get-buffer-window nn-home-buffer-name t))
         (avail (if win
                    (nn-home--window-inner-width win)
                  nn-home-content-width)))
    (max 16 (min nn-home-content-width avail))))

(defun nn-home-insert-group (group-name items &optional item-action)
  (let ((action (or item-action #'find-file))
        (width (nn-home--available-width))
        (ellipsis (if (boundp 'nn-fold-string) nn-fold-string "...")))
    (let ((start (point)))
      (insert (format "%s %s\n" nn-home-expanded-indicator group-name))
      (add-text-properties
       start (point)
       `(nn-group-header t nn-group-name ,group-name
         nn-group-open t
         face (:inherit font-lock-keyword-face))))
    (if (null items)
        (let ((start (point)))
          (insert "  (none)\n")
          (add-text-properties
           start (point)
           `(nn-group-member ,group-name
             face shadow)))
      (dolist (item items)
        (let ((start (point))
              (line (truncate-string-to-width
                     (format " %s" item) width nil nil ellipsis)))
          (insert line "\n")
          (add-text-properties
           start (point)
           `(nn-group-member ,group-name nn-item-data ,item
             nn-item-action ,action)))))))

(defun nn-home-set-margins (&optional window)
  "Center `*HOME*' symmetrically without clipping narrow windows."
  (let ((buf (get-buffer nn-home-buffer-name)))
    (when buf
      (let ((wins (if window
                      (list window)
                    (get-buffer-window-list buf nil t))))
        (dolist (win wins)
          (when (window-live-p win)
            (let* ((inner (nn-home--window-inner-width win))
                   (margin (max 0 (/ (- inner nn-home-content-width) 2))))
              (with-current-buffer buf
                (setq-local left-margin-width margin
                            right-margin-width margin))
              (set-window-margins win margin margin))))))))

(defun nn-home--on-window-size-change (&optional _frame)
  "Recalculate `*HOME*' margins when a window displaying it changes size."
  (when (and (get-buffer nn-home-buffer-name)
             (get-buffer-window nn-home-buffer-name t))
    (nn-home-set-margins)))

(defun nn-home-create ()
  (with-current-buffer (get-buffer-create nn-home-buffer-name)
    (nn-home-mode)
    (add-hook 'window-size-change-functions #'nn-home--on-window-size-change)))

(defun nn-home-render ()
  (with-current-buffer nn-home-buffer-name
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert "\n")
      (when (display-graphic-p)
        (unless nn-home-logo
          (setq nn-home-logo (create-image (concat user-lisp-directory "logo.png"))))
        (insert-image nn-home-logo)
        (insert "\n"))
      (insert (nn-home-init-string))
      (insert "\n\n")
      (nn-home-insert-group
       "Config"
       `(,user-emacs-directory ,user-lisp-directory))
      (insert "\n")
      (nn-home-insert-group
       "Recent Files"
       (seq-take recentf-list recentf-max-saved-items))
      (insert "\n")
      (nn-home-insert-group
       "Bookmarks"
       (bookmark-all-names)
       #'bookmark-jump))))

(defun nn-home--goto-first-entry ()
  "Move point to the first actionable entry in `*HOME*'."
  (goto-char (point-min))
  (unless (nn-home--entry-p)
    (nn-home-next-line)))

(defun nn-home--current-entry-id ()
  "Return an identifier for the entry at point, or nil."
  (cond
   ((get-text-property (point) 'nn-group-header)
    (list 'header (get-text-property (point) 'nn-group-name)))
   ((get-text-property (point) 'nn-item-data)
    (list 'item
          (get-text-property (point) 'nn-group-member)
          (get-text-property (point) 'nn-item-data)))
   (t nil)))

(defun nn-home--goto-entry-id (entry-id)
  "Move point to ENTRY-ID in `*HOME*'; return non-nil if found."
  (when entry-id
    (let ((found nil))
      (save-excursion
        (goto-char (point-min))
        (while (and (not found) (not (eobp)))
          (when (equal (nn-home--current-entry-id) entry-id)
            (setq found (point)))
          (forward-line 1)))
      (when found
        (goto-char found)
        (skip-chars-forward " \t" (line-end-position))
        t))))

(defun nn-home-show ()
  (interactive)
  (let ((created (not (get-buffer nn-home-buffer-name))))
    (when created
      (nn-home-create)
      (nn-home-render))
    (switch-to-buffer nn-home-buffer-name)
    (nn-home-set-margins (selected-window))
    (when (or created (not (nn-home--entry-p)))
      (nn-home--goto-first-entry))))

(defun nn-home-refresh ()
  (interactive)
  (when (eq (current-buffer) (get-buffer nn-home-buffer-name))
    (let ((entry-id (nn-home--current-entry-id)))
      (nn-home-render)
      (when (get-buffer-window nn-home-buffer-name t)
        (nn-home-set-margins))
      (unless (nn-home--goto-entry-id entry-id)
        (nn-home--goto-first-entry)))))

(defun nn-home-init ()
  "Create the dashboard after startup, without hiding command-line files."
  (let ((original (current-buffer)))
    (recentf-mode 1)
    (nn-home-create)
    (nn-home-render)
    (when (and (not noninteractive)
               (not (buffer-file-name original))
               (member (buffer-name original) '("*scratch*" "*GNU Emacs*")))
      (nn-home-show))
    (when (get-buffer-window nn-home-buffer-name t)
      (nn-home-set-margins))
    (with-current-buffer nn-home-buffer-name
      (nn-home--goto-first-entry))))

(add-hook 'emacs-startup-hook #'nn-home-init 90)
(when (daemonp)
  (add-hook 'server-after-make-frame-hook #'nn-home-init))

(keymap-global-set "C-<f1>" #'nn-home-show)

(provide 'init-home)
