;;; lang-javascript.el --- JS/TS modes with grammar-aware fallback -*- lexical-binding: t; -*-

(use-package js
  :ensure nil
  :custom
  (js-chain-indent t)
  (js-indent-level nn-indent-offset))

(defcustom nn-javascript-use-treesit t
  "Use installed JS/TS grammars, falling back to web-mode when unavailable.
Set to nil to keep web-mode for all JS/TS scripts.  No grammar or language
server is downloaded or started when choosing the mode."
  :type 'boolean
  :group 'languages)

(defun nn-javascript-auto-mode ()
  "Choose the matching installed parser for this script, or web-mode."
  (let* ((extension (file-name-extension (or buffer-file-name "")))
         (language (cond ((equal extension "tsx") 'tsx)
                         ((member extension '("ts" "mts" "cts")) 'typescript)
                         (t 'javascript))))
    (if (and nn-javascript-use-treesit (treesit-ready-p language t))
        (funcall (pcase language
                   ('typescript #'typescript-ts-mode)
                   ('tsx #'tsx-ts-mode)
                   (_ #'js-ts-mode)))
      (web-mode))))

(use-package web-mode
  :commands web-mode
  :custom (web-mode-code-indent-offset nn-indent-offset))

;; One dispatcher prevents package autoload ordering from overriding fallback.
(add-to-list 'auto-mode-alist
             '("\\.\\(?:[mc]?[jt]s\\|[jt]sx\\)\\'" . nn-javascript-auto-mode))

(dolist (source '((javascript . ("https://github.com/tree-sitter/tree-sitter-javascript" "v0.23.1"))
                  (typescript . ("https://github.com/tree-sitter/tree-sitter-typescript" "v0.23.2" "typescript/src"))
                  (tsx . ("https://github.com/tree-sitter/tree-sitter-typescript" "v0.23.2" "tsx/src"))
                  (jsdoc . ("https://github.com/tree-sitter/tree-sitter-jsdoc" "v0.23.2"))))
  (add-to-list 'treesit-language-source-alist source))

(defvar nn-typescript-jsdoc-font-lock-settings nil
  "JSDoc queries, compiled only on the first TS/TSX buffer that needs them.")

(defun my-add-jsdoc-in-typescript-ts-mode ()
  "Add JSDoc highlighting to the actual TypeScript or TSX host parser."
  (when (and (treesit-parser-list) (treesit-ready-p 'jsdoc t))
    (let ((host (if (derived-mode-p 'tsx-ts-mode) 'tsx 'typescript)))
      (setq-local treesit-range-settings
                  (append treesit-range-settings
                          (treesit-range-rules
                           :embed 'jsdoc :host host :local t
                           '(((comment) @capture (:match "\\`/\\*\\*" @capture))))))
      (unless nn-typescript-jsdoc-font-lock-settings
        (setq nn-typescript-jsdoc-font-lock-settings
              (treesit-font-lock-rules
               :language 'jsdoc :override t :feature 'document
               '((document) @font-lock-doc-face)
               :language 'jsdoc :override t :feature 'keyword
               '((tag_name) @font-lock-constant-face)
               :language 'jsdoc :override t :feature 'bracket
               '((["{" "}"]) @font-lock-bracket-face)
               :language 'jsdoc :override t :feature 'property
               '((type) @font-lock-type-face)
               :language 'jsdoc :override t :feature 'definition
               '((identifier) @font-lock-variable-face))))
      (setq-local treesit-font-lock-settings
                  (append treesit-font-lock-settings nn-typescript-jsdoc-font-lock-settings)
                  treesit-font-lock-feature-list
                  (cons (cons 'document (car treesit-font-lock-feature-list))
                        (cdr treesit-font-lock-feature-list))
                  c-ts-common--comment-regexp
                  (rx (or "comment" "line_comment" "block_comment" "description")))
      (treesit-major-mode-setup))))

(use-package typescript-ts-mode
  :ensure nil
  :commands (typescript-ts-mode tsx-ts-mode)
  :hook ((typescript-ts-mode tsx-ts-mode) . my-add-jsdoc-in-typescript-ts-mode)
  :custom (typescript-ts-mode-indent-offset nn-indent-offset))

(provide 'lang-javascript)
;;; lang-javascript.el ends here
