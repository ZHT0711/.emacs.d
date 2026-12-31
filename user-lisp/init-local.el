;;; init-local.el --- Personal commands and preferences -*- lexical-binding: t; -*-

;; 开启 delete-selection-mode：输入字符会替换选中区域
(delete-selection-mode 1)

;; 在标题栏显示路径并保留未保存指示符
(setq frame-title-format
      '(:eval (concat
               (if (and buffer-file-name (buffer-modified-p)) "● " "")
               (if buffer-file-name
                   (abbreviate-file-name buffer-file-name)
                 (buffer-name)))))

;;This is a little shortcut for me to open the file
(defun my-smart-find-file ()
  "有选区时用选区内容打开文件，否则使用 `find-file-at-point'。"
  (interactive)
  (if (use-region-p)
      (let ((file (buffer-substring-no-properties
                   (region-beginning) (region-end))))
        (find-file file))
    (call-interactively 'find-file-at-point)))
(global-set-key (kbd "C-x C-f") 'my-smart-find-file)

;;using C-c e to add cursor
(global-set-key (kbd "C-c e") 'mc/edit-lines)

;; 设置为相对行号模式
(setq display-line-numbers-type 'relative)

;; 让当前行显示绝对行号（而不是0）
(setq display-line-numbers-current-absolute t)

;; ============================================================
;;  C-;  : 按当前语言切换行或选区注释
;;  C-M-;: 在当前行末添加说明注释
;;  M-;  : C++ / simpc 中切换 /* */ 块注释（无星号）
;; ============================================================



(defun my-c++-comment-star ()
  "切换 /* */ 块注释（无星号）。已注释则取消，否则添加。"
  (interactive)
  (if (use-region-p)
      (let* ((beg (region-beginning))
             (end (region-end))
             ;; 只计算一次非空首尾位置
             (first (save-excursion
                      (goto-char beg)
                      (skip-chars-forward " \t\n")
                      (point)))
             (last  (save-excursion
                      (goto-char end)
                      (skip-chars-backward " \t\n")
                      (point))))
        ;; 用字符比较检测是否已被 /* 和 */ 包裹
        (if (and (>= (- last first) 4)       ; 至少 /*x*/ 的长度
                 (eql (char-after first) ?/)
                 (eql (char-after (1+ first)) ?*)
                 (eql (char-after (- last 2)) ?*)
                 (eql (char-after (1- last)) ?/))
            ;; 已注释 -> 取消
            (progn
              (goto-char last)
              (delete-region (- last 2) last)  ; 删除 */
              (goto-char first)
              ;; 删除头部的 /* 或 /*
              (if (eql (char-after (+ first 2)) ?\s)
                  (delete-region first (+ first 3))
                (delete-region first (+ first 2))))
          ;; 未注释 -> 添加
          (progn
            (goto-char end)
            (insert " */")
            (goto-char beg)
            (insert "/* "))))
    ;; 没有选中区域：插入空块
    (insert "/*  */")
    (backward-char 3)))

(defun my-comment-line-or-region (arg)
  "切换选区或当前行的注释，并将前缀参数 ARG 传给注释命令。"
  (interactive "*P")
  (if (use-region-p)
      (comment-dwim arg)
    (comment-or-uncomment-region (line-beginning-position)
                                (line-end-position) arg)))

(defun my-web-comment-at-line-end ()
  "按 web-mode 当前语言在行末添加说明注释，或进入已有注释。"
  (interactive "*")
  (deactivate-mark)
  (web-mode-scan)
  (end-of-line)
  (let ((context (web-mode-comment-context)))
    (if context
        (progn
          (goto-char (plist-get context :beg))
          (forward-char (length (or (plist-get context :prefix) comment-start)))
          (skip-chars-forward " \t" (line-end-position)))
      (unless (bolp) (insert " "))
      (web-mode-comment-insert))))

(defun my-comment-keybindings-setup ()
  "按当前主模式的注释语法绑定注释快捷键。"
  (local-set-key (kbd "C-;") 'my-comment-line-or-region)
  (local-set-key (kbd "C-M-;")
                 (if (derived-mode-p 'web-mode)
                     #'my-web-comment-at-line-end
                   #'comment-indent)))

(dolist (hook '(prog-mode-hook conf-mode-hook text-mode-hook))
  (add-hook hook #'my-comment-keybindings-setup))

(defun my-c/c++-mode-common-setup ()
  (local-set-key (kbd "M-;") 'my-c++-comment-star))

(add-hook 'c++-mode-hook 'my-c/c++-mode-common-setup)
(add-hook 'simpc-mode-hook 'my-c/c++-mode-common-setup)

;; 使用 Ctrl+Shift+鼠标左键 来添加或移除光标
(global-set-key (kbd "C-S-<mouse-1>") 'mc/add-cursor-on-click)

(with-eval-after-load 'multiple-cursors
  (defun mc/toggle-cursor-at-point ()
    "在光标位置添加或移除一个光标。"
    (interactive)
    (if multiple-cursors-mode
        (message "Cannot toggle cursor at point while `multiple-cursors-mode' is active.")
      (let ((existing (mc/fake-cursor-at-point)))
        (if existing
            (mc/remove-fake-cursor existing)
          (mc/create-fake-cursor-at-point)))))
  (add-to-list 'mc/cmds-to-run-once 'mc/toggle-cursor-at-point)
  (global-set-key (kbd "C-M-<") 'mc/toggle-cursor-at-point)) ; 绑定到 Ctrl+Shift+,+Alt

;;C-x C-/使用vundo
(use-package vundo
  :bind ("C-x C-/" . vundo))



;; ;; === local preference: cursor stays still 6s, blinks only after 6s idle ===
;; (defvar my/blink-delay-seconds 5.5
;;   "连续无操作多少秒后,光标才开始闪烁。")

;; (defvar my/blink-idle-timer nil)

;; (defun my/blink-stop ()
;;   "输入后:让光标实心不闪,并重新开始 6 秒倒计时。"
;;   (when my/blink-idle-timer
;;     (cancel-timer my/blink-idle-timer))
;;   (when blink-cursor-mode
;;     (blink-cursor-mode -1))
;;   (setq my/blink-idle-timer
;;         (run-with-idle-timer my/blink-delay-seconds nil #'my/blink-start)))

;; (defun my/blink-start ()
;;   "空闲满 6 秒:开始让光标闪烁。"
;;   (unless blink-cursor-mode
;;     (blink-cursor-mode 1)))

;; ;; 每执行一个命令(按键、移动光标等)都会重置倒计时
;; (add-hook 'post-command-hook #'my/blink-stop)
;; ;; 启动时立即初始化,避免刚启动的头 6 秒内光标在闪
;; (my/blink-stop)
;; ;; === end cursor-blink delay ===

;;把menu-bar干掉
(setq menu-bar-mode nil)

;;把minibuffer也干掉（等neomacs的匹配）
(setq minibuffer-frame-mode nil)

;; Keep Neomacs' cursor in the theme color instead of cycling through colors.
(with-eval-after-load 'neomacs-effects
  (customize-set-variable 'neomacs-effect-cursor-color-cycle '(:enabled nil)))

;; === nn-world current-line number face override (local preference) ===
(defun my-nn-world-line-number-face ()
  "Pink background with deep-red text for the current line number."
  (when (member 'nn-world custom-enabled-themes)
    (set-face-attribute 'line-number-current-line nil
                        :foreground "#5a1d1d" :background "#f0b0e0")))
(add-hook 'after-load-theme-hook #'my-nn-world-line-number-face)
(my-nn-world-line-number-face)
;; === end nn-world line-number face override ===

;; 以下改掉 gptel 的 api 地址（按需加载）
(with-eval-after-load 'gptel
  (setq gptel-backend
        (gptel-make-openai "DS" ; 后端名称，可自定义
          :host "api.deepseek.com"    ; 替换为你的 API 主机地址
          :endpoint "/chat/completions" ; 替换为你的 API 端点路径
          :stream t                    ; 是否启用流式传输
          :key 'gptel-api-key          ; 从 ~/.authinfo 读取（auth-source），不放明文
          :models '(deepseek-flash))) ; 可用的模型列表
  ;; gptel-model 必须与 :models 中注册的符号一致，避免请求前触发警告。
  (setq gptel-model 'deepseek-flash))

(defun my/dired-auto-hide-details (&rest _)
  (dolist (win (window-list))
    (with-current-buffer (window-buffer win)
      (when (derived-mode-p 'dired-mode)
        (let ((hide (window-combined-p win t)))
          (unless (eq dired-hide-details-mode hide)
            (dired-hide-details-mode (if hide 1 -1))))))))

;; 窗口布局变化时自动调整
(add-hook 'window-configuration-change-hook
          #'my/dired-auto-hide-details)

;; 窗口切换缓冲区时自动调整
(add-hook 'window-buffer-change-functions
          #'my/dired-auto-hide-details)

(provide 'init-local)
;;; init-local.el ends here
