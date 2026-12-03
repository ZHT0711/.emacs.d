;;; hideshow-savefold.el --- Persist hideshow folds across sessions -*- lexical-binding: t; -*-

;;; Commentary:
;; Save clean file buffers on close/exit; restore only matching file versions.
;; No timers, per-keystroke hooks, or writes for unchanged/empty fold state.

;;; Code:

(require 'cl-lib)
(require 'hideshow)

(defgroup hideshow-savefold nil
  "Persist hideshow folds across Emacs sessions."
  :group 'convenience :group 'hideshow)

(defcustom hideshow-savefold-directory
  (locate-user-emacs-file "hideshow-savefold")
  "Directory where hideshow fold data is persisted."
  :type 'directory :group 'hideshow-savefold)

(defcustom hideshow-savefold-min-folds 1
  "Minimum number of folds to persist; fewer folds remove old saved data."
  :type 'natnum :group 'hideshow-savefold)

(defvar hideshow-savefold--fpath-to-attr-table (make-hash-table :test #'equal)
  "Bounded cache of fold attributes, released when file buffers close.")
(defconst hideshow-savefold--cache-limit 128)
(defconst hideshow-savefold--max-cache-bytes (* 1024 1024))
(defconst hideshow-savefold--folds-attr 'hideshow-savefold-folds)

(defsubst hideshow-savefold--buffer-file (&optional fpath)
  "Resolve local FPATH or the current buffer's file."
  (when-let* ((file (or fpath buffer-file-name))
              ((not (file-remote-p file))))
    (expand-file-name file)))

(defalias 'hideshow-savefold--make-overlay
  (if (>= emacs-major-version 31)
      (lambda (beg end kind) (hs-make-overlay beg end kind))
    (lambda (beg end kind) (hs-make-overlay beg end kind nil nil)))
  "Call hs-make-overlay with the arity supported by this Emacs.")

(defun hideshow-savefold--attr-table-fpath (fpath)
  "Return the existing on-disk cache path for FPATH."
  (expand-file-name
   (string-replace ":" "!" (string-replace "/" "!" (expand-file-name fpath)))
   hideshow-savefold-directory))

(defun hideshow-savefold--get-attr-table (fpath)
  "Read FPATH's attributes once; ignore corrupt, oversized or wrong-type data."
  (or (gethash fpath hideshow-savefold--fpath-to-attr-table)
      (let* ((path (hideshow-savefold--attr-table-fpath fpath))
             (table
              (condition-case err
                  (if (file-exists-p path)
                      (with-temp-buffer
                        (when (> (file-attribute-size (file-attributes path))
                                 hideshow-savefold--max-cache-bytes)
                          (error "Fold cache exceeds size limit"))
                        (insert-file-contents path)
                        (let* ((read-circle nil)
                               (value (read (current-buffer))))
                          (unless (and (hash-table-p value)
                                       (<= (hash-table-count value) 16))
                            (error "Invalid fold attribute table"))
                          value))
                    (make-hash-table))
                (error
                 (message "hideshow-savefold: ignoring %s (%s)" path
                          (error-message-string err))
                 (make-hash-table)))))
        (when (>= (hash-table-count hideshow-savefold--fpath-to-attr-table)
                  hideshow-savefold--cache-limit)
          (clrhash hideshow-savefold--fpath-to-attr-table))
        (puthash fpath table hideshow-savefold--fpath-to-attr-table))))

(defun hideshow-savefold--get-attr (attr &optional fpath)
  "Read attribute ATTR for FPATH or the current file."
  (when-let* ((file (hideshow-savefold--buffer-file fpath)))
    (gethash attr (hideshow-savefold--get-attr-table file))))

(defun hideshow-savefold--set-attr (attr value &optional fpath)
  "Set attribute ATTR to VALUE for FPATH or the current file."
  (when-let* ((file (hideshow-savefold--buffer-file fpath)))
    (puthash attr value (hideshow-savefold--get-attr-table file))))

(defun hideshow-savefold--write-attrs (&optional fpath)
  "Persist all attributes without print-length truncation."
  (when-let* ((file (hideshow-savefold--buffer-file fpath)))
    (make-directory hideshow-savefold-directory t)
    (with-temp-file (hideshow-savefold--attr-table-fpath file)
      (let ((print-length nil) (print-level nil) (print-circle t))
        (prin1 (gethash file hideshow-savefold--fpath-to-attr-table)
               (current-buffer))))))

(defun hideshow-savefold--collect-folds ()
  "Collect sorted hideshow overlays, including outside any narrowing."
  (save-restriction
    (widen)
    (let (folds)
      (dolist (overlay (overlays-in (point-min) (point-max)))
        (when-let* ((kind (overlay-get overlay 'hs)))
          (push (list (overlay-start overlay) (overlay-end overlay) kind) folds)))
      (sort folds (lambda (a b) (< (car a) (car b)))))))

(defun hideshow-savefold--save ()
  "Save changed folds only for unmodified local file buffers."
  (when-let* (((not (buffer-modified-p)))
              (file (hideshow-savefold--buffer-file)))
    (condition-case err
        (let ((folds (hideshow-savefold--collect-folds)))
          (if (or (null folds) (< (length folds) hideshow-savefold-min-folds))
              (let ((path (hideshow-savefold--attr-table-fpath file)))
                (remhash file hideshow-savefold--fpath-to-attr-table)
                (when (file-exists-p path) (delete-file path)))
            (unless (and (equal folds (hideshow-savefold--get-attr hideshow-savefold--folds-attr))
                         (equal (visited-file-modtime)
                                (hideshow-savefold--get-attr 'hideshow-savefold-modtime)))
              (hideshow-savefold--set-attr hideshow-savefold--folds-attr folds)
              (hideshow-savefold--set-attr 'hideshow-savefold-modtime (visited-file-modtime))
              (hideshow-savefold--write-attrs))))
      (file-error (message "hideshow-savefold: %s" (error-message-string err))))))

(defun hideshow-savefold--restore ()
  "Restore valid fold ranges only when the saved file version still matches."
  (when (and (bound-and-true-p hs-minor-mode)
             (not (buffer-modified-p))
             (hideshow-savefold--buffer-file)
             (equal (visited-file-modtime)
                    (hideshow-savefold--get-attr 'hideshow-savefold-modtime)))
    (let ((folds (hideshow-savefold--get-attr hideshow-savefold--folds-attr)))
      (when (proper-list-p folds)
        (save-restriction
          (widen)
          (dolist (fold folds)
            (pcase fold
              (`(,beg ,end ,kind)
               (when (and (integerp beg) (integerp end)
                          (<= (point-min) beg) (< beg end) (<= end (point-max))
                          (memq kind '(code comment)))
                 (hideshow-savefold--make-overlay beg end kind))))))))))

(defun hideshow-savefold--kill-buffer ()
  "Save this buffer and release its cached attributes."
  (unwind-protect (hideshow-savefold--save)
    (when-let* ((file (hideshow-savefold--buffer-file)))
      (remhash file hideshow-savefold--fpath-to-attr-table))))

(defun hideshow-savefold--setup-buffer ()
  "Enable persistence only while this buffer has hs-minor-mode enabled."
  (if (bound-and-true-p hs-minor-mode)
      (progn
        (add-hook 'kill-buffer-hook #'hideshow-savefold--kill-buffer nil t)
        (unless (hideshow-savefold--collect-folds)
          (hideshow-savefold--restore)))
    (remove-hook 'kill-buffer-hook #'hideshow-savefold--kill-buffer t)))

(defun hideshow-savefold--save-all-buffers ()
  "Save fold state of live hideshow buffers at exit."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (bound-and-true-p hs-minor-mode)
        (hideshow-savefold--save)))))

;;;###autoload
(define-minor-mode hideshow-savefold-mode
  "Persist hideshow folds on close/exit, without periodic work."
  :global t :group 'hideshow-savefold
  (if hideshow-savefold-mode
      (progn
        (add-hook 'hs-minor-mode-hook #'hideshow-savefold--setup-buffer)
        (add-hook 'kill-emacs-hook #'hideshow-savefold--save-all-buffers)
        (dolist (buffer (buffer-list))
          (with-current-buffer buffer (hideshow-savefold--setup-buffer))))
    (remove-hook 'hs-minor-mode-hook #'hideshow-savefold--setup-buffer)
    (remove-hook 'kill-emacs-hook #'hideshow-savefold--save-all-buffers)
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (remove-hook 'kill-buffer-hook #'hideshow-savefold--kill-buffer t)))
    (clrhash hideshow-savefold--fpath-to-attr-table)))

(provide 'hideshow-savefold)
;;; hideshow-savefold.el ends here
