;;; -*- lexical-binding: t -*-
(require 'treesit)
(require 'lang-cc)
(require 'lang-elisp)
(require 'lang-javascript)
(require 'lang-python)

(use-package cmake-mode
  :mode (("/CMakeLists\\.txt\\'" . cmake-mode)
         ("\\.cmake\\'" . cmake-mode)))

(use-package jai-mode
  :vc (:url "https://github.com/valignatev/jai-mode" :rev :newest)
  :mode ("\\.jai\\'" . nn-jai-mode)
  :preface
  (defun nn-jai-mode ()
    "Load Jai lazily without changing JavaScript's global syntax settings."
    (interactive)
    (require 'js)
    ;; jai-mode 0.0.1 globally overrides these js/cc-mode constants on load.
    (let ((cpp-font-lock-keywords-source-directives cpp-font-lock-keywords-source-directives)
          (js--opt-cpp-start js--opt-cpp-start)
          (js--macro-decl-re js--macro-decl-re))
      (require 'jai-mode))
    (jai-mode)
    (setq-local cpp-font-lock-keywords-source-directives "\\_<\\_>"
                js--opt-cpp-start "\\_<\\_>"
                js--macro-decl-re "\\_<\\_>")))
(require 'lang-web)
(require 'lang-shell)
(require 'lang-org)
(require 'lang-markdown)
(require 'lang-json)
(require 'lang-yaml)

(add-to-list 'find-sibling-rules '("/\\([^/]+\\)\\.\\(\\(s[ac]\\|le\\)ss\\|styl\\)\\'" "\\1\\.css\\'"))
(add-to-list 'find-sibling-rules '("/\\([^/]+\\)\\.css\\'" "\\1\\.\\(\\(s[ac]\\|le\\)ss\\|styl\\)\\'"))

(use-package syntax
  :ensure nil
  :config
  (setq syntax-wholeline-max 1000))

(use-package text-mode
  :ensure nil
  :mode ("/.gitignore\\'" "/INSTALL\\'" "/LICENSE\\'")
  :custom (text-mode-ispell-word-completion nil))

(use-package conf-mode
  :ensure nil
  :mode ("\\.env\\..*\\'" "\\.env\\'")
  :init (add-to-list 'auto-mode-alist '("\\.env\\'" . conf-mode)))

(provide 'init-lang)
