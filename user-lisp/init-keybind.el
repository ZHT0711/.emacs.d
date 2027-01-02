;;; -*- lexical-binding: t -*-
(defun my-move-line-up ()
  (interactive)
  (transpose-lines 1)
  (forward-line -2))

(defun my-move-line-down ()
  (interactive)
  (forward-line 1)
  (transpose-lines 1)
  (forward-line -1))

(defun my-copy-line-and-move-down ()
  (interactive)
  (duplicate-line)
  (next-line 1))

(defun my-cut ()
  (interactive)
  (if (use-region-p)
      (kill-region (region-beginning) (region-end))
    (kill-whole-line)))

(defun my-copy ()
  (interactive)
  (if (use-region-p)
      (copy-region-as-kill (region-beginning) (region-end))
    (progn (kill-ring-save (line-beginning-position) (line-beginning-position 2)))))

(defun my-delete-whole-line-no-kill ()
  (interactive)
  (delete-region (line-beginning-position) (line-beginning-position 2)))

(defun my-kill ()
  (interactive)
  (when (and (buffer-file-name)
             (file-exists-p (buffer-file-name))
             (buffer-modified-p))
    (save-buffer))
  (kill-current-buffer))

(defun my-downcase-dwim ()
  (interactive)
  (if (use-region-p)
      (downcase-region (region-beginning) (region-end))
    (call-interactively #'downcase-word)))

(defun my-upcase-dwim ()
  (interactive)
  (if (use-region-p)
      (upcase-region (region-beginning) (region-end))
    (call-interactively #'upcase-word)))

(defun my-home-dired ()
  (interactive)
  (dired "~"))

(defun my-switch-to-project-root ()
  (interactive)
  (if-let* ((proj (project-current)))
      (dired (project-root proj))
    (dired default-directory)))

(defun my-surround-word (char)
  (interactive "cWrap char: ")
  (when-let* ((bnd (bounds-of-thing-at-point 'word)))
    (save-excursion
      (goto-char (cdr bnd)) (insert char)
      (goto-char (car bnd)) (insert char))))

(defun my-surround-replace (char)
  (interactive "cReplace surrounding chars with: ")
  (when-let* ((bounds (bounds-of-thing-at-point 'word)))
    (save-excursion
      (goto-char (car bounds))
      (when (search-backward-regexp "[^[:space:]]" (line-beginning-position) t)
        (delete-char 1) (insert char))
      (goto-char (cdr bounds))
      (when (search-forward-regexp "[^[:space:]]" (line-end-position) t)
        (delete-char -1) (insert char)))))

(defun my-surround-replace-pair (old-char new-char)
  (interactive "cWrap char? \ncReplace surrounding chars with: ")
  (when-let* ((bounds (bounds-of-thing-at-point 'word)))
    (save-excursion
      (goto-char (car bounds))
      (when (search-backward (string old-char) (line-beginning-position) t)
        (delete-char 1)
        (insert (string new-char)))
      (goto-char (cdr bounds))
      (when (search-forward (string old-char) (line-end-position) t)
        (delete-char -1)
        (insert (string new-char))))))

(defun my-replace-string-whole-buffer (from to)
  (interactive "sReplace: \nsWith: ")
  (replace-string from to nil (point-min) (point-max)))

(defun my-tabify-region-or-buffer ()
  "Convert aligned spaces to tabs in the active region or accessible buffer.
Use the current `tab-width'; whitespace inside strings is included."
  (interactive "*")
  (atomic-change-group
    (save-excursion
      (if (use-region-p)
          (tabify (region-beginning) (region-end))
        (tabify (point-min) (point-max))))))

(defun my-untabify-region-or-buffer ()
  "Expand tabs in the active region or accessible buffer into spaces.
Use the current `tab-width'; whitespace inside strings is included."
  (interactive "*")
  (atomic-change-group
    (save-excursion
      (if (use-region-p)
          (untabify (region-beginning) (region-end))
        (untabify (point-min) (point-max))))))

(keymap-global-set "C-!" #'my-replace-string-whole-buffer)
(keymap-global-set "C-c w p" #'my-surround-replace-pair)
(keymap-global-set "C-c w r" #'my-surround-replace)
(keymap-global-set "C-c w w" #'my-surround-word)
(keymap-global-set "C-c w t" #'my-tabify-region-or-buffer)
(keymap-global-set "C-c w s" #'my-untabify-region-or-buffer)
(keymap-global-set "C-c C-r" #'my-switch-to-project-root)
(keymap-global-set "M-l" #'my-downcase-dwim)
(keymap-global-set "M-u" #'my-upcase-dwim)
(keymap-global-set "M-<up>" #'my-move-line-up)
(keymap-global-set "M-<down>" #'my-move-line-down)
(keymap-global-set "M-w" #'my-copy)
;; (keymap-global-set "C-w" #'my-cut)   ; 已改回默认 kill-region
(keymap-global-set "C-k" #'my-cut)
(keymap-global-set "C-x k" #'my-kill)
(keymap-global-set "C-x C-k" #'kill-buffer)
(keymap-global-set "C-S-<backspace>" #'my-delete-whole-line-no-kill)
(keymap-global-set "C-," #'my-copy-line-and-move-down)
(keymap-global-set "C-~" #'my-home-dired)
(keymap-global-set "C-1" #'scroll-up-command)
(keymap-global-set "C-2" #'scroll-down-command)
(keymap-global-set "C-3" #'recenter-top-bottom)
(keymap-global-set "C-M-<up>" #'windmove-up)
(keymap-global-set "C-M-<down>" #'windmove-down)
(keymap-global-set "C-M-<left>" #'windmove-left)
(keymap-global-set "C-M-<right>" #'windmove-right)
(keymap-global-set "M-<f11>" #'toggle-frame-fullscreen)
(keymap-global-set "<escape>" #'keyboard-escape-quit)
(keymap-global-set "S-<tab>" #'indent-rigidly-left-to-tab-stop)
(keymap-global-set "C-<tab>" #'bs-cycle-next)
(keymap-global-set "C-S-<tab>" #'bs-cycle-previous)
(keymap-global-set "C-a" #'back-to-indentation)
;; Evil uses C-z to switch Emacs/Normal; C-x C-z keeps suspend-frame.
(keymap-global-set "C-S-z" #'undo-redo)

(defvar-keymap nn-evil-leader-map
  :doc "Personal commands available under SPC in Evil command states."
  "SPC" #'consult-buffer
  "b b" #'consult-buffer
  "b k" #'kill-current-buffer
  "b n" #'next-buffer
  "b p" #'previous-buffer
  "c a" #'eglot-code-actions
  "c d" #'xref-find-definitions
  "c r" #'xref-find-references
  "c x" #'consult-flymake
  "f f" #'find-file
  "f r" #'my-recentf-open
  "f s" #'save-buffer
  "g g" #'magit-status
  "g l" #'magit-log-buffer-file
  "h d" #'nn-doctor
  "o d" #'dired-jump
  "o e" #'eshell
  "o h" 'nn-home-show
  "o s" #'shell
  "o t" 'ghostel
  "q q" #'save-buffers-kill-terminal
  "q Q" #'kill-emacs
  "q r" #'restart-emacs
  "s f" #'project-find-file
  "s g" #'consult-ripgrep
  "s l" #'consult-line
  "s p" #'project-switch-project
  "t f" #'toggle-frame-fullscreen
  "t i" 'my-toggle-indent-bars
  "t l" #'display-line-numbers-mode
  "t t" #'toggle-truncate-lines
  "t w" #'whitespace-mode)

;; Apply bindings explicitly so reloading this file updates an active session.
(dolist (entry '(("SPC" . consult-buffer)
                 ("b b" . consult-buffer)
                 ("b k" . kill-current-buffer)
                 ("b n" . next-buffer)
                 ("b p" . previous-buffer)
                 ("c a" . eglot-code-actions)
                 ("c d" . xref-find-definitions)
                 ("c r" . xref-find-references)
                 ("c x" . consult-flymake)
                 ("f f" . find-file)
                 ("f r" . my-recentf-open)
                 ("f s" . save-buffer)
                 ("g g" . magit-status)
                 ("g l" . magit-log-buffer-file)
                 ("h d" . nn-doctor)
                 ("o d" . dired-jump)
                 ("o e" . eshell)
                 ("o h" . nn-home-show)
                 ("o s" . shell)
                 ("o t" . ghostel)
                 ("q q" . save-buffers-kill-terminal)
                 ("q Q" . kill-emacs)
                 ("q r" . restart-emacs)
                 ("s f" . project-find-file)
                 ("s g" . consult-ripgrep)
                 ("s l" . consult-line)
                 ("s p" . project-switch-project)
                 ("t f" . toggle-frame-fullscreen)
                 ("t i" . my-toggle-indent-bars)
                 ("t l" . display-line-numbers-mode)
                 ("t t" . toggle-truncate-lines)
                 ("t w" . whitespace-mode)))
  (keymap-set nn-evil-leader-map (car entry) (cdr entry)))

(with-eval-after-load 'evil
  ;; Keep Vim features discoverable even when familiar C-keys use Emacs commands.
  ;; Set these explicitly so reloading this file updates an existing leader map.
  (dolist (entry '(("v v" . evil-visual-char)
                   ("v l" . evil-visual-line)
                   ("v b" . evil-visual-block)
                   ("v r" . evil-visual-restore)
                   ("p p" . evil-paste-after)
                   ("p P" . evil-paste-before)
                   ("p r" . evil-paste-from-register)
                   ("p h n" . evil-paste-pop-next)
                   ("p h p" . evil-paste-pop)
                   ("u u" . evil-undo)
                   ("u r" . evil-redo)
                   ("j b" . evil-jump-backward)
                   ("j f" . evil-jump-forward)))
    (keymap-set nn-evil-leader-map (car entry) (cdr entry)))
  ;; Reuse Evil's complete native window prefix instead of copying its bindings.
  (keymap-set nn-evil-leader-map "w" evil-window-map)
  (dolist (map (list evil-normal-state-map
                     evil-visual-state-map
                     evil-motion-state-map))
    (keymap-set map "SPC" nn-evil-leader-map))
  ;; Undo the former all-state overrides when reloading an existing session.
  ;; Fresh Evil maps are left alone; only our previous Emacs commands match.
  (dolist (spec '((evil-normal-state-map evil-paste-pop-next evil-paste-pop nil)
                  (evil-visual-state-map nil nil nil)
                  (evil-motion-state-map nil nil evil-visual-block)
                  (evil-replace-state-map evil-complete-next evil-complete-previous evil-quoted-insert)
                  (evil-operator-state-map nil nil nil)))
    (dolist (binding '(("C-n" next-line 1) ("C-p" previous-line 2)
                       ("C-v" scroll-up-command 3)))
      (let ((map (symbol-value (car spec)))
            (original (nth (nth 2 binding) spec)))
        (when (eq (keymap-lookup map (car binding)) (nth 1 binding))
          (if original
              (keymap-set map (car binding) original)
            (keymap-unset map (car binding) t))))))
  ;; Restore Insert from Evil's own binding list, including C-n/p/v and C-k.
  ;; FORCE also withdraws our earlier overrides when this file is reloaded.
  (evil-update-insert-state-bindings nil nil t)
  ;; Always enter Normal from Emacs, even after previously leaving Insert.
  (keymap-set evil-emacs-state-map "C-z" #'evil-normal-state)
  (keymap-set evil-normal-state-map "] b" #'next-buffer)
  (keymap-set evil-normal-state-map "[ b" #'previous-buffer))

(use-package which-key
  :ensure nil
  :demand t
  :custom (which-key-idle-delay 0.6)
  :config
  (which-key-add-key-based-replacements
    "C-c b" "build/run"
    "C-c t" "translate"
    "C-c w" "text/whitespace"
    "C-c w t" "spaces -> tabs"
    "C-c w s" "tabs -> spaces"
    "C-c y" "insert snippet"
    "SPC SPC" "switch buffer"
    "SPC b" "buffers"
    "SPC b b" "switch buffer"
    "SPC b k" "kill buffer"
    "SPC b n" "next buffer"
    "SPC b p" "previous buffer"
    "SPC c" "code"
    "SPC c a" "code actions"
    "SPC c d" "find definition"
    "SPC c r" "find references"
    "SPC c x" "diagnostics"
    "SPC f" "files"
    "SPC f f" "find file"
    "SPC f r" "recent files"
    "SPC f s" "save file"
    "SPC g" "git"
    "SPC g g" "magit status"
    "SPC g l" "file log"
    "SPC h" "help/diagnostics"
    "SPC h d" "doctor"
    "SPC o" "open"
    "SPC o d" "dired"
    "SPC o e" "eshell"
    "SPC o h" "home dashboard"
    "SPC o s" "shell"
    "SPC o t" "terminal"
    "SPC q" "quit"
    "SPC q q" "quit emacs"
    "SPC q Q" "kill emacs"
    "SPC q r" "restart emacs"
    "SPC s" "search"
    "SPC s f" "find project file"
    "SPC s g" "ripgrep"
    "SPC s l" "search lines"
    "SPC s p" "switch project"
    "SPC t" "toggle"
    "SPC t f" "fullscreen"
    "SPC t i" "indent bars"
    "SPC t l" "line numbers"
    "SPC t t" "truncate lines"
    "SPC t w" "whitespace"
    "SPC j" "jump history"
    "SPC j b" "jump back"
    "SPC j f" "jump forward"
    "SPC p" "paste/registers"
    "SPC p p" "paste after"
    "SPC p P" "paste before"
    "SPC p r" "paste register"
    "SPC p h" "paste history"
    "SPC p h n" "next paste"
    "SPC p h p" "prev paste"
    "SPC u" "undo/redo"
    "SPC u u" "undo"
    "SPC u r" "redo"
    "SPC v" "visual selection"
    "SPC v v" "char visual"
    "SPC v l" "line visual"
    "SPC v b" "block visual"
    "SPC v r" "restore visual"
    "SPC w" "windows")
  (which-key-mode 1))

(provide 'init-keybind)
