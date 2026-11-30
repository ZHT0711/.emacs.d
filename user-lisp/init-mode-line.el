;;; -*- lexical-binding: t -*-
(require 'nerd-icons)

(setq eol-mnemonic-unix "LF"
      eol-mnemonic-dos "CRLF"
      eol-mnemonic-mac "CR"
      eol-mnemonic-undecided "?")

(setq-default mode-line-format nil)

(defvar nn-mode-line-padding 4
  "Vertical padding, in pixels, inside graphical mode lines.")

(defun nn-mode-line-apply-appearance (&optional frame)
  "Give graphical FRAME a flat, theme-matched mode line."
  (let ((frame (or frame (selected-frame))))
    (when (and (display-graphic-p frame) (not (frame-parent frame)))
      (let ((background (face-background 'default frame t))
            (foreground (face-foreground 'default frame t))
            (muted (face-foreground 'shadow frame t)))
        (dolist (face '(mode-line mode-line-active mode-line-inactive))
          (set-face-attribute
           face frame
           :background background
           :foreground (if (eq face 'mode-line-inactive) muted foreground)
           :box `(:line-width (,nn-mode-line-padding . 1) :color ,background)
           :overline nil :underline nil :inverse-video nil :weight 'normal))))))

(defun nn-mode-line-refresh-appearance (&rest _)
  "Refresh mode-line colors after a theme change."
  (dolist (frame (frame-list))
    (nn-mode-line-apply-appearance frame)))

(add-hook 'after-make-frame-functions #'nn-mode-line-apply-appearance)
(add-hook 'enable-theme-functions #'nn-mode-line-refresh-appearance)
(add-hook 'disable-theme-functions #'nn-mode-line-refresh-appearance)
(nn-mode-line-refresh-appearance)

(defun nn-mode-line--segment (text &optional face)
  "Add spacing before nonempty TEXT, optionally using FACE."
  (when (and (stringp text) (not (string-empty-p text)))
    (let ((body (copy-sequence text)))
      (when face
        (add-face-text-property 0 (length body) face t body))
      (concat "  " body))))

(defvar nn-mode-line--prog-modes-cache nil)
(defvar-local nn-mode-line--vc-cache nil)
(defvar-local nn-mode-line--eglot-cache nil)
(defvar-local nn-mode-line--flymake-cache nil)
(defvar-local nn-mode-line--flymake-counts '(0 0 0))

(defvar nn-mode-line-icon-height 0.85
  "Nerd icon height relative to mode-line text.
Keep this local to the mode line so completion and file icons are unchanged.")
(defvar nn-mode-line-icon-adjust 0.1
  "Vertical raise for mode-line Nerd icons, in character-height units.")

(defun nn-mode-line--icon (function name)
  "Return icon NAME from FUNCTION with consistent mode-line metrics."
  (let ((icon (funcall function name
                       :height nn-mode-line-icon-height
                       :v-adjust nn-mode-line-icon-adjust)))
    ;; Do not synthesize bold glyphs when the surrounding label is bold.
    (add-face-text-property 0 (length icon)
                            '(:weight normal :slant normal) nil icon)
    icon))

(defconst nn-mode-line-error
  (nn-mode-line--icon #'nerd-icons-codicon "nf-cod-error"))
(defconst nn-mode-line-warning
  (nn-mode-line--icon #'nerd-icons-codicon "nf-cod-warning"))
(defconst nn-mode-line-info
  (nn-mode-line--icon #'nerd-icons-codicon "nf-cod-info"))
(defconst nn-mode-line-git
  (nn-mode-line--icon #'nerd-icons-powerline "nf-pl-branch"))
(defconst nn-mode-line-vim
  (let ((icon (nn-mode-line--icon #'nerd-icons-devicon "nf-dev-vim")))
    (add-face-text-property 0 (length icon) '(:foreground "#019733") nil icon)
    icon)
  "Vim logo in fixed Vim green, independent of state, theme and focus.")
(defconst nn-mode-line-emacs-background "#7F5AB6"
  "Emacs purple used for the Emacs-state badge.")
(defconst nn-mode-line-emacs
  (let ((icon (nn-mode-line--icon #'nerd-icons-sucicon "nf-custom-emacs")))
    (add-face-text-property 0 (length icon) '(:foreground "#FFFFFF") nil icon)
    icon)
  "Emacs Nerd Font logo with readable contrast on the purple badge.")

(defun nn-mode-line--prop (text help cmd)
  (propertize
   text
   'mouse-face 'highlight
   'help-echo help
   'local-map (let ((map (make-sparse-keymap)))
                (keymap-set map "<mode-line> <mouse-1>" cmd)
                map)))

(defun nn-mode-line-vc-format ()
  (or nn-mode-line--vc-cache
      (setq nn-mode-line--vc-cache
            (if-let* ((root (vc-root-dir))
                      (backend (vc-responsible-backend root)))
                (let ((branch (string-trim-left
                               (substring-no-properties
                                (or (vc-call-backend backend 'mode-line-string root) ""))
                               "[A-Za-z]+[-:] ?")))
                  (concat nn-mode-line-git " "
                          (if (string-empty-p branch) "?" branch)))
              ""))))

(defun nn-mode-line-flymake-format ()
  (when (bound-and-true-p flymake-mode)
    (or nn-mode-line--flymake-cache
        (setq nn-mode-line--flymake-cache
              (let (segments)
                (dolist (entry (list (cons nn-mode-line-error (nth 0 nn-mode-line--flymake-counts))
                                    (cons nn-mode-line-warning (nth 1 nn-mode-line--flymake-counts))
                                    (cons nn-mode-line-info (nth 2 nn-mode-line--flymake-counts))))
                  (when (> (cdr entry) 0)
                    (push (format "%s %d" (car entry) (cdr entry)) segments)))
                (nn-mode-line--prop
                 (string-join (nreverse segments) " ")
                 "mouse-1: diagnostics" #'flymake-show-buffer-diagnostics))))))

(defun nn-mode-line-eglot-format ()
  (or nn-mode-line--eglot-cache
      (when (bound-and-true-p eglot--managed-mode)
        (setq nn-mode-line--eglot-cache
              (nn-mode-line--prop
               (pcase (alist-get major-mode eglot-server-programs)
                 ((and (pred stringp) name) name)
                 (`(,name . ,_) name)
                 (_ "lsp"))
               "mouse-1: LSP log"
               (lambda () (interactive)
                 (if-let* ((s (eglot-current-server))
                           (buf (eglot--stderr-buffer s)))
                     (switch-to-buffer-other-window buf)
                   (message "No LSP server"))))))))

(defun nn-mode-line-position-format ()
  (when display-line-numbers-mode
    (nn-mode-line--prop
     (format "L%s C%s"
             (format-mode-line "%l")
             (format-mode-line "%c"))
     "mouse-1: goto line:col"
     (lambda () (interactive)
       (let ((input (read-string "Goto line:col (e.g. 42:10): ")))
         (when (string-match "^\\([0-9]+\\)\\(?::\\([0-9]+\\)\\)?$" input)
           (goto-line (string-to-number (match-string 1 input)))
           (when (match-string 2 input)
             (move-to-column (string-to-number (match-string 2 input))))))))))

(defun nn-mode-line-encoding-format ()
  (nn-mode-line--prop
   (symbol-name buffer-file-coding-system)
   "mouse-1: encoding"
   (lambda () (interactive)
     (let* ((coding (read-coding-system "Coding system: "))
            (action (completing-read "Action: " '("Save" "Reopen") nil t)))
       (if (string= action "Save")
           (progn (set-buffer-file-coding-system coding)
                  (message "Save as %s" coding))
         (revert-buffer-with-coding-system coding)
         (save-buffer))))))

(defun nn-mode-line--prog-modes ()
  (or nn-mode-line--prog-modes-cache
      (setq nn-mode-line--prog-modes-cache
            (let ((modes '()))
              (dolist (entry auto-mode-alist)
                (let ((mode (cdr entry)))
                  (when (and (symbolp mode)
                             (not (memq mode modes))
                             (not (memq mode '(fundamental-mode special-mode))))
                    (push mode modes))))
              (sort (mapcar (lambda (m) (string-trim-right (symbol-name m) "-mode$")) modes)
                    #'string<)))))

(defun nn-mode-line-mode-icon ()
  "Return the current language's Nerd Font icon.
Use file extensions for editing modes shared by multiple languages."
  (let* ((file (or buffer-file-name (buffer-name)))
         (extension (file-name-extension file)))
    (cond
     ((derived-mode-p 'simpc-mode)
      (nn-mode-line--icon
       #'nerd-icons-icon-for-mode
       (if (member extension '("C" "cc" "cpp" "cxx" "c++" "hpp" "hxx" "h++"
                               "cppm" "ixx"))
           'c++-mode
         'c-mode)))
     ((derived-mode-p 'web-mode)
      (nn-mode-line--icon
       #'nerd-icons-icon-for-file
       (concat "mode."
               (pcase (nn-mode-line-mode-name)
                 ("JavaScript" "js")
                 ("TypeScript" "ts")
                 (name (downcase name))))))
     (t (nn-mode-line--icon #'nerd-icons-icon-for-mode major-mode)))))

(defun nn-mode-line-mode-name ()
  "Return a language-aware label for the current major mode."
  (or (when (derived-mode-p 'web-mode)
        (let ((extension (downcase
                          (or (file-name-extension
                               (or buffer-file-name (buffer-name))) ""))))
          (pcase extension
            ((or "js" "mjs" "cjs") "JavaScript")
            ((or "ts" "mts" "cts") "TypeScript")
            ("jsx" "JSX")
            ("tsx" "TSX")
            ((or "html" "htm" "xhtml") "HTML")
            ("vue" "Vue")
            ("svelte" "Svelte")
            ((or "php" "phtml") "PHP")
            ("erb" "ERB")
            ("ejs" "EJS")
            ("twig" "Twig")
            ((or "jinja" "jinja2") "Jinja")
            (_ (pcase (bound-and-true-p web-mode-content-type)
                 ("javascript" "JavaScript")
                 ("typescript" "TypeScript")
                 ("jsx" "JSX")
                 ("html" "HTML")
                 ("xml" "XML")
                 ("json" "JSON"))))))
      (string-trim-right (symbol-name major-mode) "-mode$")))

(defun nn-mode-line-mode-format ()
  (nn-mode-line--prop
   (nn-mode-line--tag
    (concat (nn-mode-line-mode-icon) " " (nn-mode-line-mode-name))
    'subtext0 'shadow)
   (format "Major mode: %s\nmouse-1: switch major mode" major-mode)
   (lambda () (interactive)
     (let* ((name (completing-read "Language: " (nn-mode-line--prog-modes) nil t))
            (mode (intern (concat name "-mode"))))
       (when (commandp mode)
         (funcall mode))))))

(defun nn-mode-line--accent-face (color fallback-face)
  "Use theme COLOR for active mode lines, falling back to FALLBACK-FACE."
  (if (mode-line-window-selected-p)
      `(:foreground ,(if (and (memq 'catppuccin custom-enabled-themes)
                              (fboundp 'catppuccin-color))
                         (catppuccin-color color)
                       (face-foreground fallback-face nil t))
        :weight bold)
    'shadow))

(defun nn-mode-line--tag (text color fallback-face &optional background-override foreground-override)
  "Give TEXT a theme-matched tab with accent COLOR.
Preserve icon metrics.  Optional overrides color only this badge."
  (let* ((accent (if foreground-override
                     (list :foreground foreground-override :weight 'bold)
                   (nn-mode-line--accent-face color fallback-face)))
         (background (or background-override
                         (if (and (memq 'catppuccin custom-enabled-themes)
                                  (fboundp 'catppuccin-color))
                             (catppuccin-color
                              (if (mode-line-window-selected-p) 'surface0 'mantle))
                           (face-background 'mode-line-inactive nil t))))
         (face (append (if (listp accent)
                           accent
                         (list :foreground (face-foreground accent nil t)))
                       (when (and background (color-defined-p background))
                         (list :background background
                               :box (list :line-width '(2 . 1)
                                          :color background)))))
         (body (copy-sequence text)))
    ;; Appending the label face keeps the icon's Nerd Font and normal weight.
    (add-face-text-property 0 (length body) face t body)
    (concat (propertize " " 'face face) body
            (propertize " " 'face face))))

(defun nn-mode-line-modified-format ()
  "Show a small indicator for unsaved changes to a visited file."
  (when (and buffer-file-name (buffer-modified-p))
    (propertize "●"
                'face (nn-mode-line--accent-face 'peach 'warning)
                'help-echo "Unsaved changes")))

(defun nn-mode-line-evil-format ()
  "Return a theme-colored label for the current buffer's Evil state."
  (when (and (bound-and-true-p evil-local-mode)
             (bound-and-true-p evil-state))
    (let ((state (pcase evil-state
                   ('normal '("NORMAL" blue font-lock-function-name-face))
                   ('insert '("INSERT" green font-lock-string-face))
                   ('visual '("VISUAL" mauve font-lock-keyword-face))
                   ('emacs '("EMACS" mauve font-lock-keyword-face))
                   (_ (list (upcase (symbol-name evil-state))
                            'overlay1 'shadow)))))
      (propertize
       (nn-mode-line--tag
        (concat (if (eq evil-state 'emacs) nn-mode-line-emacs nn-mode-line-vim)
                " " (car state))
        (nth 1 state) (nth 2 state)
        (when (eq evil-state 'emacs) nn-mode-line-emacs-background)
        (when (eq evil-state 'emacs) "#FFFFFF"))
       'help-echo "Current Evil state"))))

(define-advice vc-refresh-state (:after (&rest _) reset-nn-vc-cache)
  (setq nn-mode-line--vc-cache nil))

(define-advice flymake--handle-report (:after (&rest _) reset-nn-flymake-cache)
  (let ((diagnostics (flymake-diagnostics)))
    (setq nn-mode-line--flymake-cache nil
          nn-mode-line--flymake-counts
          (mapcar
           (lambda (type)
             (let ((severity (flymake--severity type))
                   (count 0))
               (dolist (diagnostic diagnostics count)
                 (when (= severity (flymake--severity
                                    (flymake-diagnostic-type diagnostic)))
                   (setq count (1+ count))))))
           '(:error :warning :note)))))

(define-advice eglot--managed-mode (:after (&rest _) reset-nn-eglot-cache)
  (setq nn-mode-line--eglot-cache nil))

(defconst nn-mode-line-format
  '("%e"
    (:eval (nn-mode-line--segment (nn-mode-line-evil-format)))
    (:eval (nn-mode-line--segment (nn-mode-line-modified-format)))
    (:eval (nn-mode-line--segment (nn-mode-line-vc-format)))
    (:eval (nn-mode-line--segment (nn-mode-line-flymake-format)))
    (:eval (nn-mode-line--segment (nn-mode-line-eglot-format) 'shadow))
    "  " mode-line-misc-info
    mode-line-format-right-align
    (:eval (nn-mode-line--segment (nn-mode-line-position-format)))
    (:eval (nn-mode-line--segment (nn-mode-line-encoding-format) 'shadow))
    (:eval (nn-mode-line--segment (if current-input-method "C" "A") 'shadow))
    (:eval (nn-mode-line--segment (nn-mode-line-mode-format) 'shadow))
    "  "))

(dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook dired-mode-hook))
  (add-hook hook
            (lambda ()
              (setq nn-mode-line--vc-cache nil
                    nn-mode-line--eglot-cache nil
                    nn-mode-line--flymake-cache nil)
              (setq-local mode-line-format nn-mode-line-format))))

(provide 'init-mode-line)
