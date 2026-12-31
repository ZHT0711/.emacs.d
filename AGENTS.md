# AGENTS.md

Contributor and coding-agent guide for `ZHT0711/.emacs.d`.

## Local Pre-commit Guardrails

Install and run the pre-commit hooks locally so formatting, git-ignore hygiene, Elisp syntax, and Python checks stay aligned with `.github/workflows/ci.yml`:

```sh
pre-commit install
pre-commit run --all-files
```

The configured hooks in `.pre-commit-config.yaml` enforce:
- Baseline hygiene (`check-merge-conflict`, `trailing-whitespace`, `check-yaml`, `check-json`)
- Git-ignore hygiene (`git ls-files -i -c --exclude-standard`)
- Balanced parentheses across Emacs Lisp files (`emacs --batch -Q ... check-parens`)
- Python syntax compilation (`python3 -m py_compile`) and unit tests (`python3 -m unittest discover -s tests -p 'test_*.py' -v`)

## CI Verification Commands

Run these commands locally before opening a pull request (matching `.github/workflows/ci.yml`):

```sh
# 1. Git-ignore hygiene
git ls-files -i -c --exclude-standard

# 2. Check balanced parentheses in all tracked Elisp files
mapfile -t el_files < <(git ls-files '*.el')
emacs --batch -Q --eval '(progn
  (dolist (file command-line-args-left)
    (with-temp-buffer
      (insert-file-contents file)
      (emacs-lisp-mode)
      (check-parens)))
  (setq command-line-args-left nil))' "${el_files[@]}"

# 3. Run offline-safe ERT tests
emacs --batch -Q \
  --eval '(setq user-emacs-directory (expand-file-name "./"))' \
  -L user-lisp \
  -L user-lisp/package/hideshow-savefold \
  -l init-def \
  -l init-environment \
  -l init-home \
  -l hideshow-savefold \
  --eval '(setq-default display-fill-column-indicator-character ?\s)' \
  --eval '(add-hook (quote prog-mode-hook) (function hs-minor-mode))' \
  --eval '(hideshow-savefold-mode 1)' \
  -l tests/upstream-features-tests.el \
  -l tests/mode-line-tests.el \
  --eval '(ert-run-tests-batch-and-exit "\\`nn-\\(executable-cache\\|environment-preferences\\|home-does-not-hide-files\\|winner-restores-window-layout\\|column-guide-stipple\\|fold-\\|init-def-\\|mode-line-\\)")'

# 4. Compile and test Python helpers
python3 -m py_compile \
  user-lisp/package/live-server/live-server.py \
  tests/windows-gc/run.py \
  tests/test_live_server.py
python3 -m unittest discover -s tests -p 'test_*.py' -v
```
