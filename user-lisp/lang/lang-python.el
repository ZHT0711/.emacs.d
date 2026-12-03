;;; lang-python.el --- Lazy Python integration -*- lexical-binding: t; -*-

(use-package python
  :ensure nil
  :mode ("/\\(?:Pipfile\\|\\.?flake8\\)\\'" . conf-mode)
  :custom
  (python-check-command nil)
  (python-indent-guess-indent-offset-verbose nil)
  :config
  ;; Python 3.13+ pyrepl mishandles SIGINT in some comint terminals.
  ;; Apply only to Python subprocesses, without changing the global environment.
  (add-to-list 'python-shell-process-environment "PYTHON_BASIC_REPL=1"))

(provide 'lang-python)
;;; lang-python.el ends here
