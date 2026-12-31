;;; init-doctor.el --- In-Emacs environment and dependency diagnostics -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar nn-font-detection-results nil
  "Alist of font detection results recorded by `init-font'.")

(defconst nn-min-emacs-major-version 31
  "Minimum GNU Emacs major version targeted by this configuration.")

(defconst nn-doctor-buffer-name "*NN-Doctor*"
  "Name of the diagnostic report buffer created by `nn-doctor'.")

(defconst nn-doctor-font-specs
  '((default "Default monospace"
             ("Ioskeley Mono" "IBM Plex Mono" "JetBrains Mono"
              "Iosevka SS13" "Cascadia Mono")
             "Install Ioskeley Mono (IoskeleyMono.zip TTF) or another supported monospace font.")
    (chinese "Chinese fallback"
             ("LXGW WenKai Mono" "Sarasa Mono SC" "Microsoft YaHei"
              "DengXian" "Simhei" "Noto Sans CJK SC")
             "Install LXGW WenKai Mono or Sarasa Mono SC for crisp CJK rendering.")
    (symbol "Symbol font"
            ("Segoe UI Symbol" "Apple Symbols" "Symbol")
            "Install a system symbol font if Unicode symbols appear as boxes.")
    (emoji "Emoji font"
           ("Segoe UI Emoji" "Apple Color Emoji" "Noto Color Emoji")
           "Install Noto Color Emoji (or OS emoji font) for emoji glyphs.")
    (nerd-font "Nerd Font icons"
               ("Symbols Nerd Font Mono")
               "Install Symbols Nerd Font Mono; without it mode-line and bookmark icons (user-lisp/init-navigation.el) will render as missing glyphs."))
  "Font checks inspected by `nn-doctor' in graphical Emacs sessions.")

(defconst nn-doctor-binary-specs
  '(("git" fail
     "Required for package cloning, VC, and Magit. Install Git and ensure it is on PATH.")
    ("rg" warn
     "Optional for fast project search; built-in grep fallback is active. Install ripgrep (rg).")
    ("ctags" warn
     "Optional for Citre tag generation (user-lisp/init-navigation.el). Install universal-ctags.")
    ("readtags" warn
     "Optional for Citre tag lookup (user-lisp/init-navigation.el). Install universal-ctags.")
    ("ls" warn
     "Optional for Dired external listing; built-in ls-lisp fallback is used when absent.")
    ("aspell" warn
     "Optional for Flyspell/ispell spell checking. Install aspell and dictionaries.")
    ("clangd" warn
     "Optional for C/C++ Eglot LSP support. Install clangd (LLVM/clang-tools)."))
  "External CLI binaries inspected by `nn-doctor' via `executable-find'.")

(defun nn-check-emacs-version ()
  "Warn (non-blocking) if Emacs is older than `nn-min-emacs-major-version'.
Returns non-nil when the version meets the requirement, nil otherwise."
  (if (< emacs-major-version nn-min-emacs-major-version)
      (progn
        (display-warning
         'nn
         (format "This configuration targets GNU Emacs %d+ (running %s). Some settings may be unavailable; run M-x nn-doctor for diagnostics."
                 nn-min-emacs-major-version emacs-version)
         :warning)
        nil)
    t))

(defun nn-doctor--lookup-font (category candidates)
  "Return matched font family name for CATEGORY, using cached results if present."
  (let ((recorded (and (boundp 'nn-font-detection-results)
                       (assq category nn-font-detection-results))))
    (if recorded
        (plist-get (cdr recorded) :matched)
      (cl-loop for font in candidates
               when (and (fboundp 'find-font)
                         (find-font (font-spec :family font)))
               return font))))

(defun nn-doctor--collect-version-checks ()
  "Collect Emacs version check entries."
  (if (>= emacs-major-version nn-min-emacs-major-version)
      (list (list :status 'ok
                  :label "GNU Emacs"
                  :detail (format "v%s (meets %d+ requirement)"
                                  emacs-version nn-min-emacs-major-version)
                  :hint nil))
    (list (list :status 'warn
                :label "GNU Emacs"
                :detail (format "v%s (targets GNU Emacs %d+)"
                                emacs-version nn-min-emacs-major-version)
                :hint (format "Upgrade to GNU Emacs %d+ for full support of Emacs 31+ settings."
                              nn-min-emacs-major-version)))))

(defun nn-doctor--collect-display-checks ()
  "Collect display mode and font check entries."
  (if (display-graphic-p)
      (cons (list :status 'ok
                  :label "Display mode"
                  :detail (format "GUI (%s)" (window-system))
                  :hint nil)
            (mapcar
             (lambda (spec)
               (pcase-let ((`(,cat ,label ,candidates ,hint) spec))
                 (let ((matched (nn-doctor--lookup-font cat candidates)))
                   (if matched
                       (list :status 'ok
                             :label label
                             :detail (format "found (%s)" matched)
                             :hint nil)
                     (list :status 'warn
                           :label label
                           :detail (format "missing (checked: %s)"
                                           (string-join candidates ", "))
                           :hint hint)))))
             nn-doctor-font-specs))
    (list (list :status 'ok
                :label "Display mode"
                :detail "TUI (terminal)"
                :hint nil)
          (list :status 'ok
                :label "GUI fonts"
                :detail "skipped (terminal manages fonts and Nerd Font icons)"
                :hint nil))))

(defun nn-doctor--collect-binary-checks ()
  "Collect external binary check entries via `executable-find'."
  (mapcar
   (lambda (spec)
     (pcase-let ((`(,cmd ,missing-status ,hint) spec))
       (let ((path (executable-find cmd)))
         (if path
             (list :status 'ok
                   :label cmd
                   :detail path
                   :hint nil)
           (list :status missing-status
                 :label cmd
                 :detail "not found in exec-path"
                 :hint hint)))))
   nn-doctor-binary-specs))

(defun nn-doctor--status-tag (status)
  "Return a propertized status badge for STATUS."
  (pcase status
    ('ok   (propertize "[OK]  " 'face 'success))
    ('warn (propertize "[WARN]" 'face 'warning))
    ('fail (propertize "[FAIL]" 'face 'error))
    (_     "[INFO]")))

(defun nn-doctor--insert-section (title checks)
  "Insert formatted section TITLE and CHECKS into the current buffer."
  (insert (propertize (format "== %s ==\n" title) 'face 'bold))
  (dolist (entry checks)
    (let ((status (plist-get entry :status))
          (label (plist-get entry :label))
          (detail (plist-get entry :detail))
          (hint (plist-get entry :hint)))
      (insert (format "  %s %-20s %s\n"
                      (nn-doctor--status-tag status)
                      label
                      detail))
      (when hint
        (insert (propertize (format "           Hint: %s\n" hint)
                            'face 'shadow)))))
  (insert "\n"))

(defun nn-doctor--render-buffer (buf)
  "Render the diagnostic report into BUF."
  (let* ((version-checks (nn-doctor--collect-version-checks))
         (display-checks (nn-doctor--collect-display-checks))
         (binary-checks (nn-doctor--collect-binary-checks))
         (all-checks (append version-checks display-checks binary-checks))
         (ok-count (cl-count 'ok all-checks :key (lambda (c) (plist-get c :status))))
         (warn-count (cl-count 'warn all-checks :key (lambda (c) (plist-get c :status))))
         (fail-count (cl-count 'fail all-checks :key (lambda (c) (plist-get c :status)))))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize "NN Emacs Doctor Report\n" 'face '(:weight bold :height 1.1)))
        (insert (format "System: %s | User dir: %s\n\n"
                        system-type user-emacs-directory))
        (nn-doctor--insert-section "Emacs Version" version-checks)
        (nn-doctor--insert-section "Display & Fonts" display-checks)
        (nn-doctor--insert-section "External Binaries" binary-checks)
        (insert (propertize
                 (format "Summary: %d OK, %d WARN, %d FAIL\n"
                         ok-count warn-count fail-count)
                 'face 'bold))
        (insert (propertize "Press `g' to refresh or `q' to quit.\n" 'face 'shadow))
        (goto-char (point-min)))
      (special-mode)
      (setq-local revert-buffer-function
                  (lambda (&rest _)
                    (nn-doctor--render-buffer (current-buffer)))))))

;;;###autoload
(defun nn-doctor ()
  "Run environment diagnostics and display the `*NN-Doctor*' report buffer."
  (interactive)
  (let ((buf (get-buffer-create nn-doctor-buffer-name)))
    (nn-doctor--render-buffer buf)
    (pop-to-buffer buf)
    buf))

(provide 'init-doctor)
;;; init-doctor.el ends here
