;;; -*- lexical-binding: t -*-

(use-package js
  :ensure nil
  :custom
  (js-chain-indent t)
  (js-indent-level nn-indent-offset))

;; One lightweight mode for occasional JS/TS scripts, including JSX and TSX.
;; web-mode recognizes the content type from the extension; no grammar or
;; language-server process is required just to open and read a script.
(use-package web-mode
  :mode "\\.\\(?:[mc]?[jt]s\\|[jt]sx\\)\\'"
  :custom
  (web-mode-code-indent-offset nn-indent-offset))

(provide 'lang-javascript)
