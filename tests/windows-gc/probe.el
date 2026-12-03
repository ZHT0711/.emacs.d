;;; win-gc-probe.el --- Compare GC policies in the same Windows GUI -*- lexical-binding: t; -*-
(require 'cl-lib)
(require 'json)
(unless (and (eq system-type 'windows-nt) (fboundp 'igc-info))
  (error "This benchmark requires Windows Emacs with MPS"))
(defvar nn-bench-policy (getenv "NN_GC_POLICY"))
(defvar nn-bench-root (file-name-as-directory (getenv "NN_BENCH_ROOT")))
(defvar nn-bench-start (current-time))
(defvar nn-bench-measurements nil)
(defvar nn-bench-gc-records nil)
(defvar nn-bench-last-gc 0.0)
(defvar nn-bench-upstream-timer nil)
(defvar nn-bench-compat-calls nil)
(defun nn-bench-compat-gc (function &rest args)
  (let ((start (current-time)))
    (prog1 (apply function args)
      (push (list :time (float-time)
                  :seconds (float-time (time-subtract (current-time) start)))
            nn-bench-compat-calls))))
(advice-add 'garbage-collect :around #'nn-bench-compat-gc)
(defun nn-bench-post-gc ()
  (push (list :elapsed gc-elapsed :delta (- gc-elapsed nn-bench-last-gc)
              :time (float-time) :collections gcs-done
              :idle_seconds (when (current-idle-time) (float-time (current-idle-time))))
        nn-bench-gc-records)
  (setq nn-bench-last-gc gc-elapsed))
(add-hook 'post-gc-hook #'nn-bench-post-gc)
(setq user-emacs-directory
      (file-name-as-directory (or (getenv "NN_CONFIG_ROOT") (expand-file-name "~/.emacs.d/")))
      package-user-dir (expand-file-name "elpa" user-emacs-directory)
      nn-directory (concat nn-bench-root "state/")
      treesit-extra-load-path (list (expand-file-name "tree-sitter" user-emacs-directory)))
(make-directory nn-directory t)
(load (expand-file-name "early-init.el" user-emacs-directory) nil t)
(cond ((equal nn-bench-policy "upstream")
       (remove-hook 'emacs-startup-hook #'my-restore-gc-settings)
       (setq gc-cons-threshold most-positive-fixnum
             gc-cons-percentage most-positive-fixnum)
       (setq nn-bench-upstream-timer (run-with-idle-timer 5 t #'garbage-collect)))
      ((not (equal nn-bench-policy "personal")) (error "Unknown policy")))
(require 'package)
(package-initialize)
(setq use-package-ensure-function (lambda (&rest _) t))
(load (expand-file-name "init.el" user-emacs-directory) nil t)
(defun nn-bench-checkpoint (phase)
  (let ((data (list :phase phase :policy nn-bench-policy
                    :time (float-time) :gcs gcs-done :gc_seconds gc-elapsed
                    :threshold gc-cons-threshold :percentage gc-cons-percentage
                    :idle_seconds (when (current-idle-time) (float-time (current-idle-time)))
                    :metrics (vconcat (reverse nn-bench-measurements))
                    :igc (vconcat (mapcar #'vconcat
                                         (cl-remove-if-not
                                          (lambda (entry) (member (car entry)
                                                                 '("committed" "spare-committed" "reserved" "pause-time")))
                                          (igc-info))))
                    :compat_gc_calls (vconcat (reverse nn-bench-compat-calls))
                    :gc_records (vconcat (reverse nn-bench-gc-records)))))
    (with-temp-file (concat nn-bench-root phase ".json")
      (insert (json-serialize data)))))
(defun nn-bench-measure (name function)
  (let ((start (current-time)) (count gcs-done) (gc-time gc-elapsed))
    (funcall function)
    (push (list :name name :seconds (float-time (time-subtract (current-time) start))
                :gcs (- gcs-done count) :gc_seconds (- gc-elapsed gc-time))
          nn-bench-measurements)))
(defun nn-bench-work ()
  (condition-case err
      (let (buffers completion-table packet)
        (nn-bench-checkpoint "startup")
        (nn-bench-measure
         "first-use"
         (lambda ()
           (dolist (file '("sample.el" "sample.ts" "sample.py"))
             (find-file (concat nn-bench-root "fixtures/" file))
             (push (current-buffer) buffers)
             (goto-char (point-max))
             (insert "\n")
             ;; Use the normal pre/post command hooks, lazy packages and display.
             (execute-kbd-macro "x")
             (font-lock-ensure)
             (redisplay t))))
        (nn-bench-checkpoint "loaded")
        (dotimes (i 60)
          (nn-bench-measure
           "edit"
           (lambda ()
             (switch-to-buffer (nth (% i 3) buffers))
             (goto-char (point-max))
             (execute-kbd-macro "x")
             (let ((beg (max (point-min) (- (point-max) 1200))))
               (font-lock-flush beg (point-max))
               (font-lock-ensure beg (point-max)))
             (redisplay t))))
        (nn-bench-checkpoint "edited")
        ;; Deterministic replay of completion matching and JSON/LSP decoding.
        ;; This is a bounded busy burst, not a live language-server measurement.
        (setq completion-table
              (cl-loop for i below 4000 collect (format "item-%05d-check" i))
              packet (with-temp-buffer
                       (insert-file-contents (concat nn-bench-root "fixtures/response.json"))
                       (buffer-string)))
        (dotimes (_ 720)
          (nn-bench-measure
           "completion-json"
           (lambda ()
             (let ((matches (completion-all-completions
                             "item check" completion-table nil 10))
                   (response (json-parse-string packet :object-type 'plist)))
               (unless (and matches (= (length (plist-get response :items)) 1000))
                 (error "Incomplete replay"))))))
        (nn-bench-checkpoint "active")
        (run-with-timer 6 nil (lambda () (nn-bench-checkpoint "idle6")))
        (run-with-timer
         12 nil
         (lambda ()
           (nn-bench-checkpoint "idle12")
           (with-temp-file (concat nn-bench-root "messages.log")
             (insert (with-current-buffer "*Messages*" (buffer-string))))
           (kill-emacs 0))))
    (error (with-temp-file (concat nn-bench-root "error.el") (prin1 err (current-buffer)))
           (kill-emacs 1))))
(add-hook 'emacs-startup-hook
          (lambda ()
            (push (list :name "startup"
                        :seconds (float-time (time-subtract (current-time) nn-bench-start))
                        :gcs gcs-done :gc_seconds gc-elapsed) nn-bench-measurements)
            (run-with-timer 0.2 nil #'nn-bench-work)) 110)
