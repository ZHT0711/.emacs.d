;;; -*- lexical-binding: t -*-

;; Font download link
;; [Ioskeley Mono](https://github.com/ahatem/IoskeleyMono)
;; [IBM Plex Mono](https://github.com/IBM/plex)
;; [Iosevka SS13](https://github.com/be5invis/Iosevka)
;; [LXGW WenKai Mono](https://github.com/lxgw/LxgwWenKai)
;; [Maple Mono](https://github.com/subframe7536/maple-font)
;; [Sarasa Mono SC](https://github.com/be5invis/Sarasa-Gothic)

(require 'cl-lib)

(defvar nn-font-detection-results nil
  "Alist recording font detection results from `init-font'.
Each entry has the form (CATEGORY . (:matched FONT-OR-NIL :candidates LIST)).")

(defun nn-font--record-result (category candidates matched)
  "Record MATCHED font (or nil) for CATEGORY among CANDIDATES."
  (setf (alist-get category nn-font-detection-results)
        (list :matched matched :candidates candidates))
  matched)

;; Default
(let* ((candidates '("Ioskeley Mono" "IBM Plex Mono" "JetBrains Mono"
                     "Iosevka SS13" "Cascadia Mono"))
       (matched (cl-loop for font in candidates
                         when (find-font (font-spec :family font))
                         do (set-face-attribute 'default nil :family font :height 140)
                         and return font)))
  (nn-font--record-result 'default candidates matched))
;; Chinese
(let* ((candidates '("LXGW WenKai Mono" "Sarasa Mono SC"
                     "Microsoft YaHei" "DengXian" "Simhei"
                     "Noto Sans CJK SC"))
       (matched (cl-loop for font in candidates
                         for spec = (font-spec :family font)
                         when (find-font spec)
                         do (progn
                              (setf (alist-get font face-font-rescale-alist nil nil #'equal) 1.3)
                              (set-fontset-font t 'han spec))
                         and return font)))
  (nn-font--record-result 'chinese candidates matched))
;; Symbol
(let* ((candidates '("Segoe UI Symbol" "Apple Symbols" "Symbol"))
       (matched (cl-loop for font in candidates
                         for spec = (font-spec :family font)
                         when (find-font spec)
                         do (set-fontset-font t 'symbol font)
                         and return font)))
  (nn-font--record-result 'symbol candidates matched))
;; Emoji
(let* ((candidates '("Segoe UI Emoji" "Apple Color Emoji" "Noto Color Emoji"))
       (matched (cl-loop for font in candidates
                         for spec = (font-spec :family font)
                         when (find-font spec)
                         do (set-fontset-font t 'emoji spec)
                         and return font)))
  (nn-font--record-result 'emoji candidates matched))
;; Nerd Fonts
(let* ((candidates '("Symbols Nerd Font Mono"))
       (matched (cl-loop for font in candidates
                         for spec = (font-spec :family font)
                         when (find-font spec)
                         do (progn
                              (set-fontset-font t '(#xe000 . #xf8ff) spec)
                              (set-fontset-font t '(#xf0000 . #xfffff) spec))
                         and return font)))
  (nn-font--record-result 'nerd-font candidates matched))
;; Extra
(let* ((candidates '("Maple Mono Normal"))
       (matched (cl-loop for font in candidates
                         for spec = (font-spec :family font)
                         when (find-font spec)
                         do (progn
                              (setf (alist-get font face-font-rescale-alist nil nil #'equal) 0.95)
                              (cl-loop for char in '(?λ ?┌ ?─ ?│ ?├ ?╰ ?►)
                                       do (set-fontset-font t char spec nil 'prepend)))
                         and return font)))
  (nn-font--record-result 'extra candidates matched))

;; Font Ligature
;; (cl-loop for chars in '("::" "..." "->" "=>" "<=" ">=" "!==" "!=" "===" "==")
;;          for key = (aref chars 0)
;;          do (set-char-table-range
;;              composition-function-table  key
;;              (nconc (char-table-range composition-function-table key)
;;                     `(,(vector (regexp-quote chars) 0 'font-shape-gstring)))))

(defun nn-print-install-font ()
  (interactive)
  (with-current-buffer (scratch-buffer)
    (let ((sorted
           (sort (delete-dups (delete "" (font-family-list)))
                 #'string<))
          prev)
      (dolist (f sorted)
        (unless (and prev (string-prefix-p (concat prev " ") f))
          (insert f "\n")
          (setq prev f))))
    (goto-char (point-min))))

(provide 'init-font)
