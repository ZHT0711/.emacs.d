;;; home-tests.el --- Offline ERT tests for user-lisp/init-home.el -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'init-def)
(require 'init-home)

(defmacro nn-home-test-with-clean-state (&rest body)
  "Run BODY with isolated `*HOME*' buffer, recentf, bookmarks, and resize hooks."
  (declare (indent 0))
  `(let ((recentf-list nil)
         (recentf-max-saved-items 5)
         (bookmark-alist nil)
         (window-size-change-functions (copy-sequence window-size-change-functions)))
     (when (get-buffer nn-home-buffer-name)
       (kill-buffer nn-home-buffer-name))
     (unwind-protect
         (progn ,@body)
       (when (get-buffer nn-home-buffer-name)
         (kill-buffer nn-home-buffer-name)))))

(ert-deftest nn-home-keymap-safe-keys-and-terminal-return ()
  (should (eq (keymap-lookup nn-home-keymap "q") #'quit-window))
  (should-not (eq (keymap-lookup nn-home-keymap "q") #'kill-emacs))
  (should (eq (keymap-lookup nn-home-keymap "RET") #'nn-home-return-action))
  (should (eq (keymap-lookup nn-home-keymap "<return>") #'nn-home-return-action))
  (should (eq (keymap-lookup nn-home-keymap "n") #'nn-home-next-line))
  (should (eq (keymap-lookup nn-home-keymap "p") #'nn-home-previous-line))
  (should (eq (keymap-lookup nn-home-keymap "g") #'nn-home-refresh)))

(ert-deftest nn-home-kill-buffer-and-show-recreates ()
  (nn-home-test-with-clean-state
    (nn-home-create)
    (nn-home-render)
    (should (get-buffer nn-home-buffer-name))
    (with-current-buffer nn-home-buffer-name
      (should-not (memq #'ignore kill-buffer-query-functions)))
    (should (kill-buffer nn-home-buffer-name))
    (should-not (get-buffer nn-home-buffer-name))
    (save-window-excursion
      (nn-home-show)
      (should (get-buffer nn-home-buffer-name))
      (should (eq (current-buffer) (get-buffer nn-home-buffer-name)))
      (should (nn-home--entry-p)))))

(ert-deftest nn-home-responsive-margins-and-no-80col-clipping ()
  (nn-home-test-with-clean-state
    (let* ((long-item (make-string 72 ?a))
           (recentf-list (list long-item)))
      (nn-home-create)
      (save-window-excursion
        (switch-to-buffer nn-home-buffer-name)
        (let ((win (selected-window)))
          ;; 80-column window: symmetric margins of 8, leaving 64 columns for items.
          (let ((recorded-margins nil))
            (cl-letf (((symbol-function 'nn-home--window-inner-width) (lambda (_) 80))
                      ((symbol-function 'set-window-margins)
                       (lambda (_w left &optional right)
                         (setq recorded-margins (cons left right)))))
              (nn-home-set-margins win)
              (should (equal recorded-margins '(8 . 8)))
              (should (= left-margin-width 8))
              (should (= right-margin-width 8))
              (should (= (nn-home--available-width) 64))))
          ;; Narrow 50-column window: margins clamp to 0 and items truncate to 50.
          (let ((recorded-margins nil))
            (cl-letf (((symbol-function 'nn-home--window-inner-width) (lambda (_) 50))
                      ((symbol-function 'set-window-margins)
                       (lambda (_w left &optional right)
                         (setq recorded-margins (cons left right)))))
              (nn-home-set-margins win)
              (should (equal recorded-margins '(0 . 0)))
              (should (= left-margin-width 0))
              (should (= right-margin-width 0))
              (should (= (nn-home--available-width) 50))
              (nn-home-render)
              (goto-char (point-min))
              (should (search-forward (substring long-item 0 20) nil t))
              (should (<= (string-width (buffer-substring-no-properties
                                         (line-beginning-position)
                                         (line-end-position)))
                          50))))
          ;; Wide 140-column window: symmetric margins of 38.
          (let ((recorded-margins nil))
            (cl-letf (((symbol-function 'nn-home--window-inner-width) (lambda (_) 140))
                      ((symbol-function 'set-window-margins)
                       (lambda (_w left &optional right)
                         (setq recorded-margins (cons left right)))))
              (nn-home-set-margins win)
              (should (equal recorded-margins '(38 . 38))))))))))

(ert-deftest nn-home-resize-hook-deduplicated-and-named ()
  (nn-home-test-with-clean-state
    (setq window-size-change-functions nil)
    (cl-letf (((symbol-function 'recentf-mode) #'ignore))
      (dotimes (_ 4)
        (nn-home-init)))
    (should (= 1 (cl-count #'nn-home--on-window-size-change
                           window-size-change-functions)))
    (should-not (cl-some #'functionp
                         (cl-remove-if #'symbolp window-size-change-functions)))))

(ert-deftest nn-home-fold-indicators-and-empty-state-placeholders ()
  (nn-home-test-with-clean-state
    (nn-home-create)
    (nn-home-render)
    (with-current-buffer nn-home-buffer-name
      ;; Empty Recent Files and Bookmarks show placeholder lines.
      (goto-char (point-min))
      (should (search-forward (format "%s Recent Files" nn-home-expanded-indicator) nil t))
      (forward-line 1)
      (should (string-match-p "(none)" (buffer-substring-no-properties
                                        (line-beginning-position)
                                        (line-end-position))))
      (should-not (nn-home--entry-p))
      ;; Toggle Config header updates indicator from [-] to [+] and back.
      (goto-char (point-min))
      (should (search-forward (format "%s Config" nn-home-expanded-indicator) nil t))
      (goto-char (line-beginning-position))
      (nn-home-return-action)
      (should (string-prefix-p (format "%s Config" nn-home-collapsed-indicator)
                               (buffer-substring-no-properties
                                (line-beginning-position)
                                (line-end-position))))
      (should-not (get-text-property (point) 'nn-group-open))
      (nn-home-return-action)
      (should (string-prefix-p (format "%s Config" nn-home-expanded-indicator)
                               (buffer-substring-no-properties
                                (line-beginning-position)
                                (line-end-position))))
      (should (get-text-property (point) 'nn-group-open)))))

(ert-deftest nn-home-refresh-preserves-point-or-lands-on-first-entry ()
  (nn-home-test-with-clean-state
    (let ((recentf-list '("/tmp/first-file.el" "/tmp/second-file.el")))
      (nn-home-create)
      (nn-home-render)
      (with-current-buffer nn-home-buffer-name
        ;; Select the second recent file, refresh, and verify point stays on it.
        (goto-char (point-min))
        (should (search-forward "/tmp/second-file.el" nil t))
        (goto-char (line-beginning-position))
        (skip-chars-forward " \t")
        (should (equal (get-text-property (point) 'nn-item-data) "/tmp/second-file.el"))
        (nn-home-refresh)
        (should (equal (get-text-property (point) 'nn-item-data) "/tmp/second-file.el"))
        (should (< (point) (point-max)))
        ;; Remove the selected item, refresh, and verify point falls back to first entry.
        (setq recentf-list '("/tmp/first-file.el"))
        (nn-home-refresh)
        (should (nn-home--entry-p))
        (should (< (point) (point-max)))
        (should (equal (get-text-property (point) 'nn-group-name) "Config"))))))

(provide 'home-tests)
;;; home-tests.el ends here
