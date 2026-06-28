;;; mdx-xwidget-preview.el --- MDX live preview in Emacs xwidgets -*- lexical-binding: t; -*-

;; Drop this file somewhere on `load-path`, then:
;;   (require 'mdx-xwidget-preview)
;;   (add-hook 'markdown-mode-hook #'mdx-xwidget-preview-mode)
;;   (add-hook 'mdx-mode-hook #'mdx-xwidget-preview-mode) ; if you have one

(require 'face-remap)
(require 'project nil t)
(require 'seq)
(require 'subr-x)
(require 'url-parse)
(require 'browse-url)
(require 'xwidget nil t)

(defgroup mdx-xwidget-preview nil
  "Preview MDX/Markdown through a local web dev server in xwidgets."
  :group 'tools)

(defcustom mdx-xwidget-preview-command '("bun" "dev")
  "Command used to start the MDX dev server."
  :type '(repeat string))

(defcustom mdx-xwidget-preview-url "http://localhost:3000"
  "URL opened in the xwidget preview."
  :type 'string)

(defcustom mdx-xwidget-preview-root-files
  '("package.json" "bun.lock" "bun.lockb" "pnpm-lock.yaml" "yarn.lock" ".git")
  "Files/directories used to find the project root."
  :type '(repeat string))

(defcustom mdx-xwidget-preview-reload-on-save nil
  "When non-nil, force a full preview reload after saving."
  :type 'boolean)

(defcustom mdx-xwidget-preview-hide-webkit-chrome t
  "When non-nil, hide Emacs mode/header lines in preview buffers."
  :type 'boolean)

(defcustom mdx-xwidget-preview-buffer-name "Preview"
  "Buffer name used for MDX preview xwidget buffers."
  :type 'string)

(defcustom mdx-xwidget-preview-window-padding 1
  "Side padding, in Emacs columns, around preview xwidget windows."
  :type 'integer)

(defcustom mdx-xwidget-preview-kill-server-on-emacs-exit t
  "When non-nil, stop the preview server when Emacs exits."
  :type 'boolean)

(defcustom mdx-xwidget-preview-kill-server-on-buffer-kill nil
  "When non-nil, stop the preview server when a preview source buffer is killed."
  :type 'boolean)

(defcustom mdx-xwidget-preview-kill-server-on-preview-kill t
  "When non-nil, stop the preview server when the xwidget preview is killed."
  :type 'boolean)

(defcustom mdx-xwidget-preview-highlight-cursor t
  "When non-nil, highlight the current Markdown block in the preview."
  :type 'boolean)

(defcustom mdx-xwidget-preview-live-edits t
  "When non-nil, send unsaved buffer edits to the preview."
  :type 'boolean)

(defcustom mdx-xwidget-preview-live-edit-delay 0
  "Idle delay before sending unsaved edits to the preview.
A value of 0 sends each edit immediately as a splice."
  :type 'number)

(defcustom mdx-xwidget-preview-insert-column-offset 0
  "Columns to advance the preview caret while Evil is in insert state."
  :type 'integer)

(defcustom mdx-xwidget-preview-source-list-marker "❧"
  "Glyph used to prettify Markdown list markers in the source buffer.
Set to nil to keep literal Markdown markers visible."
  :type '(choice (const nil) string))

(defcustom mdx-xwidget-preview-source-heading-font-family "Tiempos Fine"
  "Font family used for Markdown headings in the source buffer.
Set to nil to keep the theme's heading font."
  :type '(choice (const nil) string))

(defcustom mdx-xwidget-preview-source-body-font-family "Inter Variable"
  "Font family used for non-code Markdown source text.
Set to nil to keep the theme's body font."
  :type '(choice (const nil) string))

(defcustom mdx-xwidget-preview-source-code-font-family "Berkeley Mono"
  "Font family used for Markdown source code blocks and inline code."
  :type '(choice (const nil) string))

(defcustom mdx-xwidget-preview-source-code-background nil
  "Background used for Markdown code blocks in the source buffer.
Set to nil to keep the theme's code-block background."
  :type '(choice (const nil) string))

(defvar mdx-xwidget-preview--process nil)
(defvar mdx-xwidget-preview--buffer-name "*mdx-preview-dev-server*")
(defvar mdx-xwidget-preview--external-title-prefix "__mdx_external_link__")
(defvar-local mdx-xwidget-preview--last-highlighted-position nil)
(defvar-local mdx-xwidget-preview--live-edit-timer nil)
(defvar-local mdx-xwidget-preview--browser-in-sync nil)
(defvar-local mdx-xwidget-preview--source-face-remaps nil)
(defvar-local mdx-xwidget-preview--preview-buffer nil)

(defvar mdx-xwidget-preview--source-font-lock-keywords
  '((mdx-xwidget-preview--compose-source-list-marker)))

(defvar-keymap mdx-xwidget-preview-mode-map
  :doc "Keymap for `mdx-xwidget-preview-mode'."
  "C-c C-p" #'mdx-xwidget-preview-open-beside
  "C-c C-o" #'mdx-xwidget-preview-open
  "C-c C-r" #'mdx-xwidget-preview-reload
  "C-c C-R" #'mdx-xwidget-preview-restart
  "C-c C-s" #'mdx-xwidget-preview-start
  "C-c C-k" #'mdx-xwidget-preview-stop
  "C-c C-?" #'mdx-xwidget-preview-status)

(defun mdx-xwidget-preview--compose-source-list-marker (limit)
  "Compose Markdown list markers before LIMIT."
  (when (and mdx-xwidget-preview-source-list-marker
             (re-search-forward "^\\([[:space:]]*\\)\\([-*+]\\)\\([[:space:]]\\)" limit t))
    (compose-region (match-beginning 2) (match-end 2) mdx-xwidget-preview-source-list-marker)
    t))

(defun mdx-xwidget-preview--heading-faces ()
  "Return Markdown heading faces that exist in this Emacs."
  (seq-filter #'facep
              '(markdown-header-face
                markdown-header-face-1
                markdown-header-face-2
                markdown-header-face-3
                markdown-header-face-4
                markdown-header-face-5
                markdown-header-face-6)))

(defun mdx-xwidget-preview--code-faces ()
  "Return Markdown code faces that exist in this Emacs."
  (seq-filter #'facep
              '(markdown-code-face
                markdown-inline-code-face
                markdown-pre-face
                markdown-language-keyword-face
                markdown-gfm-checkbox-face)))

(defun mdx-xwidget-preview--remember-face-remap (cookie)
  "Remember face remap COOKIE for later cleanup."
  (push cookie mdx-xwidget-preview--source-face-remaps))

(defun mdx-xwidget-preview--enable-source-body-font ()
  "Use the preview body font in the source buffer."
  (when mdx-xwidget-preview-source-body-font-family
    (mdx-xwidget-preview--remember-face-remap
     (face-remap-add-relative
      'default
      `(:family ,mdx-xwidget-preview-source-body-font-family)))))

(defun mdx-xwidget-preview--enable-source-heading-font ()
  "Use the preview heading font in the source buffer."
  (when mdx-xwidget-preview-source-heading-font-family
    (dolist (face (mdx-xwidget-preview--heading-faces))
      (mdx-xwidget-preview--remember-face-remap
       (face-remap-add-relative
        face
        `(:family ,mdx-xwidget-preview-source-heading-font-family))))))

(defun mdx-xwidget-preview--source-code-face-attributes ()
  "Return source code face attributes."
  (append
   (when mdx-xwidget-preview-source-code-font-family
     `(:family ,mdx-xwidget-preview-source-code-font-family))
   (when mdx-xwidget-preview-source-code-background
     `(:background ,mdx-xwidget-preview-source-code-background))))

(defun mdx-xwidget-preview--enable-source-code-face ()
  "Use a distinct face for Markdown code in the source buffer."
  (let ((attributes (mdx-xwidget-preview--source-code-face-attributes)))
    (when attributes
      (dolist (face (mdx-xwidget-preview--code-faces))
        (mdx-xwidget-preview--remember-face-remap
         (face-remap-add-relative face attributes))))))

(defun mdx-xwidget-preview--disable-source-face-remaps ()
  "Remove source face remaps."
  (mapc #'face-remap-remove-relative mdx-xwidget-preview--source-face-remaps)
  (setq mdx-xwidget-preview--source-face-remaps nil))

(defun mdx-xwidget-preview--enable-source-pretties ()
  "Enable source-buffer prettification."
  (font-lock-add-keywords nil mdx-xwidget-preview--source-font-lock-keywords 'append)
  (mdx-xwidget-preview--enable-source-body-font)
  (mdx-xwidget-preview--enable-source-heading-font)
  (mdx-xwidget-preview--enable-source-code-face)
  (font-lock-flush))

(defun mdx-xwidget-preview--disable-source-pretties ()
  "Disable source-buffer prettification."
  (font-lock-remove-keywords nil mdx-xwidget-preview--source-font-lock-keywords)
  (mdx-xwidget-preview--disable-source-face-remaps)
  (remove-text-properties (point-min) (point-max) '(composition nil))
  (font-lock-flush))

(defun mdx-xwidget-preview-root ()
  "Return a plausible MDX project root."
  (or (when-let* ((project (and (fboundp 'project-current) (project-current nil))))
        (expand-file-name (project-root project)))
      (seq-some (lambda (file)
                  (when-let* ((root (locate-dominating-file default-directory file)))
                    (expand-file-name root)))
                mdx-xwidget-preview-root-files)
      default-directory))

(defun mdx-xwidget-preview-start ()
  "Start the configured MDX dev server unless it is already running."
  (interactive)
  (if (process-live-p mdx-xwidget-preview--process)
      (message "MDX preview server already running")
    (let* ((default-directory (mdx-xwidget-preview-root))
           (buffer (get-buffer-create mdx-xwidget-preview--buffer-name))
           (program (car mdx-xwidget-preview-command))
           (args (cdr mdx-xwidget-preview-command)))
      (setq mdx-xwidget-preview--process
            (apply #'start-process "mdx-preview" buffer program args))
      (set-process-sentinel mdx-xwidget-preview--process
                            #'mdx-xwidget-preview--process-sentinel)
      (set-process-query-on-exit-flag mdx-xwidget-preview--process nil)
      (message "Started MDX preview server in %s: %s"
               default-directory
               (string-join mdx-xwidget-preview-command " ")))))

(defun mdx-xwidget-preview--process-sentinel (process _event)
  "Forget PROCESS when the preview server exits."
  (unless (process-live-p process)
    (when (eq process mdx-xwidget-preview--process)
      (setq mdx-xwidget-preview--process nil))))

(defun mdx-xwidget-preview-stop ()
  "Stop the MDX dev server started by `mdx-xwidget-preview-start'."
  (interactive)
  (when (process-live-p mdx-xwidget-preview--process)
    (interrupt-process mdx-xwidget-preview--process)
    (run-at-time 0.5 nil #'mdx-xwidget-preview--kill-if-live
                 mdx-xwidget-preview--process))
  (setq mdx-xwidget-preview--process nil)
  (message "Stopped MDX preview server"))

(defun mdx-xwidget-preview--kill-if-live (process)
  "Kill PROCESS if it ignored the graceful stop signal."
  (when (process-live-p process)
    (kill-process process)))

(defun mdx-xwidget-preview-status ()
  "Report preview server status."
  (interactive)
  (if (process-live-p mdx-xwidget-preview--process)
      (message "MDX preview server running: %s" mdx-xwidget-preview-url)
    (message "MDX preview server is not running from Emacs")))

(defun mdx-xwidget-preview--stop-on-exit ()
  "Stop managed preview server when Emacs exits."
  (when mdx-xwidget-preview-kill-server-on-emacs-exit
    (mdx-xwidget-preview-stop)))

(add-hook 'kill-emacs-hook #'mdx-xwidget-preview--stop-on-exit)

(defun mdx-xwidget-preview--frame-preview-buffers (frame)
  "Return preview buffers shown in FRAME."
  (seq-uniq
   (seq-keep (lambda (window)
               (let ((buffer (window-buffer window)))
                 (when (buffer-local-value 'mdx-xwidget-preview--preview-buffer buffer)
                   buffer)))
             (window-list frame 'no-minibuf))))

(defun mdx-xwidget-preview--delete-frame (frame)
  "Clean up preview buffers and server when FRAME is deleted."
  (let ((buffers (mdx-xwidget-preview--frame-preview-buffers frame)))
    (when buffers
      (let ((mdx-xwidget-preview-kill-server-on-preview-kill nil))
        (mapc #'kill-buffer buffers))
      (mdx-xwidget-preview-stop))))

(add-hook 'delete-frame-functions #'mdx-xwidget-preview--delete-frame)

(defun mdx-xwidget-preview-restart ()
  "Restart the configured MDX dev server."
  (interactive)
  (mdx-xwidget-preview-stop)
  (mdx-xwidget-preview-start))

(defun mdx-xwidget-preview-open (&optional new-session)
  "Open `mdx-xwidget-preview-url' in an xwidget browser.
With prefix arg NEW-SESSION, open a fresh xwidget session."
  (interactive "P")
  (unless (fboundp 'xwidget-webkit-browse-url)
    (user-error "This Emacs was not built with xwidget-webkit support"))
  (mdx-xwidget-preview-start)
  (xwidget-webkit-browse-url mdx-xwidget-preview-url new-session)
  (run-at-time 0.05 nil #'mdx-xwidget-preview-polish-buffers))

(defun mdx-xwidget-preview-open-beside ()
  "Open the preview beside the current Markdown buffer."
  (interactive)
  (let ((source-window (selected-window)))
    (select-window (or (window-in-direction 'right)
                       (split-window-right)))
    (mdx-xwidget-preview-open nil)
    (select-window source-window)))

(defun mdx-xwidget-preview-polish-buffers ()
  "Hide noisy Emacs chrome from MDX preview xwidget buffers."
  (when mdx-xwidget-preview-hide-webkit-chrome
    (dolist (window (window-list))
      (with-current-buffer (window-buffer window)
        (when (eq major-mode 'xwidget-webkit-mode)
          (setq-local mode-line-format nil)
          (setq-local header-line-format nil)
          (setq-local tab-line-format nil)
          (setq-local cursor-type nil)
          (setq-local mdx-xwidget-preview--preview-buffer t)
          (when (bound-and-true-p hl-line-mode)
            (hl-line-mode -1))
          (set-window-fringes window 0 0)
          (set-window-margins window mdx-xwidget-preview-window-padding mdx-xwidget-preview-window-padding)
          (set-window-scroll-bars window nil nil nil nil)
          (rename-buffer mdx-xwidget-preview-buffer-name t)
          (add-hook 'kill-buffer-hook #'mdx-xwidget-preview--kill-preview-buffer nil t)
          (mdx-xwidget-preview--install-external-link-handler)
          (force-mode-line-update))))))

(defun mdx-xwidget-preview--install-external-link-handler ()
  "Make preview links open in the user's browser instead of xwidget."
  (when-let* ((widget (mdx-xwidget-preview--matching-widget)))
    (xwidget-webkit-execute-script
     widget
     (format
      "(() => {
        if (window.__mdxExternalLinksInstalled) return;
        window.__mdxExternalLinksInstalled = true;
        document.addEventListener('click', (event) => {
          const link = event.target && event.target.closest && event.target.closest('a[href]');
          if (!link) return;
          const href = link.href;
          if (!href || href.startsWith(location.origin)) return;
          event.preventDefault();
          document.title = %s + href;
        }, true);
      })()"
      (json-encode mdx-xwidget-preview--external-title-prefix)))))

(defun mdx-xwidget-preview--maybe-open-external-link (widget)
  "Open external link encoded in WIDGET title, when present."
  (when (and (xwidgetp widget)
             (xwidget-live-p widget)
             (fboundp 'xwidget-webkit-title))
    (when-let* ((title (ignore-errors (xwidget-webkit-title widget))))
      (when (and (stringp title)
                 (string-prefix-p mdx-xwidget-preview--external-title-prefix title))
        (let ((url (string-remove-prefix mdx-xwidget-preview--external-title-prefix title)))
          (xwidget-webkit-execute-script widget "document.title = document.location.href")
          (browse-url url))))))

(defun mdx-xwidget-preview--xwidget-callback-advice (widget _event-type)
  "Handle preview xwidget callback events for WIDGET."
  (mdx-xwidget-preview--maybe-open-external-link widget))

(when (fboundp 'xwidget-webkit-callback)
  (advice-add #'xwidget-webkit-callback
              :after #'mdx-xwidget-preview--xwidget-callback-advice))

(defun mdx-xwidget-preview--matching-widget ()
  "Return a live xwidget whose URI starts with `mdx-xwidget-preview-url'."
  (when (boundp 'xwidget-list)
    (seq-find (lambda (widget)
                (and (xwidgetp widget)
                     (xwidget-live-p widget)
                     (fboundp 'xwidget-webkit-uri)
                     (let ((uri (ignore-errors (xwidget-webkit-uri widget))))
                       (and (stringp uri)
                            (string-prefix-p mdx-xwidget-preview-url uri)))))
              xwidget-list)))

(defun mdx-xwidget-preview-reload ()
  "Reload the MDX xwidget preview."
  (interactive)
  (if-let* ((widget (mdx-xwidget-preview--matching-widget)))
      (xwidget-webkit-execute-script widget "location.reload()")
    (mdx-xwidget-preview-open nil)))

(defun mdx-xwidget-preview-send-buffer ()
  "Send current buffer contents to the xwidget preview."
  (interactive)
  (when (and mdx-xwidget-preview-live-edits
             (not (minibufferp))
             (buffer-file-name))
    (when-let* ((widget (mdx-xwidget-preview--matching-widget)))
      (xwidget-webkit-execute-script
       widget
       (format "window.updateNoteSource && window.updateNoteSource(%s)"
               (json-encode (buffer-substring-no-properties (point-min) (point-max)))))
      (setq mdx-xwidget-preview--browser-in-sync t))))

(defun mdx-xwidget-preview-send-edit (begin end length)
  "Send the last buffer edit as a splice to the xwidget preview."
  (when (and mdx-xwidget-preview-live-edits
             mdx-xwidget-preview--browser-in-sync
             (not (minibufferp))
             (buffer-file-name))
    (when-let* ((widget (mdx-xwidget-preview--matching-widget)))
      (xwidget-webkit-execute-script
       widget
       (format "window.applyNoteEdit && window.applyNoteEdit(%d, %d, %s)"
               (1- begin)
               (+ (1- begin) length)
               (json-encode (buffer-substring-no-properties begin end)))))))

(defun mdx-xwidget-preview--after-change (begin end length)
  "Send a live preview update after a buffer change."
  (if (<= mdx-xwidget-preview-live-edit-delay 0)
      (progn
        (cond
         ((not mdx-xwidget-preview--browser-in-sync)
          (mdx-xwidget-preview-send-buffer))
         ((mdx-xwidget-preview-insert-state-p)
          (mdx-xwidget-preview-send-edit begin end length))
         (t
          (mdx-xwidget-preview-send-buffer)))
        (mdx-xwidget-preview-highlight-current-line))
    (mdx-xwidget-preview--schedule-live-edit)))

(defun mdx-xwidget-preview--schedule-live-edit ()
  "Debounce sending unsaved edits to the preview."
  (when mdx-xwidget-preview--live-edit-timer
    (cancel-timer mdx-xwidget-preview--live-edit-timer))
  (setq mdx-xwidget-preview--live-edit-timer
        (run-with-idle-timer mdx-xwidget-preview-live-edit-delay
                             nil
                             #'mdx-xwidget-preview--flush-live-edit
                             (current-buffer))))

(defun mdx-xwidget-preview--flush-live-edit (buffer)
  "Send BUFFER contents to the preview after an idle delay."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (setq mdx-xwidget-preview--live-edit-timer nil)
      (mdx-xwidget-preview-send-buffer)
      (mdx-xwidget-preview-highlight-current-line))))

(defun mdx-xwidget-preview-source-column ()
  "Return point's source column, ignoring visual hiding/pretty display."
  (- (point) (line-beginning-position)))

(defun mdx-xwidget-preview-insert-state-p ()
  "Return non-nil when Evil is currently inserting text."
  (and (boundp 'evil-state)
       (eq evil-state 'insert)))

(defun mdx-xwidget-preview-visual-state-p ()
  "Return non-nil when Evil is currently selecting text."
  (and (boundp 'evil-state)
       (memq evil-state '(visual vline vblock))))

(defun mdx-xwidget-preview-source-point-at (position)
  "Return source line and column at POSITION."
  (save-excursion
    (goto-char position)
    (cons (line-number-at-pos)
          (- (point) (line-beginning-position)))))

(defun mdx-xwidget-preview-visual-range ()
  "Return selected source range as line/column pairs."
  (let* ((begin (region-beginning))
         (end (region-end))
         (inclusive-end (if (> end begin) (1- end) end)))
    (cons (mdx-xwidget-preview-source-point-at begin)
          (mdx-xwidget-preview-source-point-at inclusive-end))))

(defun mdx-xwidget-preview-after-space-p ()
  "Return non-nil when point is just after source whitespace."
  (and (> (point) (line-beginning-position))
       (save-excursion
         (backward-char 1)
         (looking-at-p "[[:space:]]"))))

(defun mdx-xwidget-preview-preview-column ()
  "Return the source column to show in the preview."
  (+ (mdx-xwidget-preview-source-column)
     (if (and (mdx-xwidget-preview-insert-state-p)
              (not (mdx-xwidget-preview-after-space-p)))
         mdx-xwidget-preview-insert-column-offset
       0)))

(defun mdx-xwidget-preview-show-block-p ()
  "Return non-nil when the preview should show block highlighting."
  t)

(defun mdx-xwidget-preview-show-caret-p ()
  "Return non-nil when the preview should show the caret."
  t)

(defun mdx-xwidget-preview-show-rail-p ()
  "Return non-nil when the preview should show the special-block rail."
  (mdx-xwidget-preview-insert-state-p))

(defun mdx-xwidget-preview-highlight-current-line ()
  "Highlight point or the active visual selection in the xwidget preview."
  (interactive)
  (when mdx-xwidget-preview-highlight-cursor
    (if (and (mdx-xwidget-preview-visual-state-p) (use-region-p))
        (mdx-xwidget-preview-highlight-visual-range)
      (mdx-xwidget-preview-highlight-point))))

(defun mdx-xwidget-preview-highlight-visual-range ()
  "Highlight the active visual selection in the xwidget preview."
  (let* ((range (mdx-xwidget-preview-visual-range))
         (start (car range))
         (end (cdr range))
         (cache-key (list 'range start end)))
    (unless (equal cache-key mdx-xwidget-preview--last-highlighted-position)
      (setq mdx-xwidget-preview--last-highlighted-position cache-key)
      (when-let* ((widget (mdx-xwidget-preview--matching-widget)))
        (xwidget-webkit-execute-script
         widget
         (format "window.highlightSourceRange && window.highlightSourceRange(%d, %d, %d, %d)"
                 (car start)
                 (cdr start)
                 (car end)
                 (cdr end)))))))

(defun mdx-xwidget-preview-highlight-point ()
  "Highlight point in the xwidget preview."
  (let* ((line (line-number-at-pos))
         (column (mdx-xwidget-preview-preview-column))
         (show-block (mdx-xwidget-preview-show-block-p))
         (show-caret (mdx-xwidget-preview-show-caret-p))
         (show-rail (mdx-xwidget-preview-show-rail-p))
         (cache-key (list 'point line column show-block show-caret show-rail)))
    (unless (equal cache-key mdx-xwidget-preview--last-highlighted-position)
      (setq mdx-xwidget-preview--last-highlighted-position cache-key)
      (when-let* ((widget (mdx-xwidget-preview--matching-widget)))
        (xwidget-webkit-execute-script
         widget
         (format "window.highlightSourcePosition && window.highlightSourcePosition(%d, %d, %s, %s, %s)"
                 line
                 column
                 (if show-block "true" "false")
                 (if show-caret "true" "false")
                 (if show-rail "true" "false")))))))

(defun mdx-xwidget-preview--after-save ()
  (mdx-xwidget-preview-send-buffer)
  (if mdx-xwidget-preview-reload-on-save
      (progn
        (mdx-xwidget-preview-reload)
        (run-at-time 0.2 nil #'mdx-xwidget-preview-highlight-current-line))
    (run-at-time 0.05 nil #'mdx-xwidget-preview-highlight-current-line)))

(defun mdx-xwidget-preview--kill-preview-buffer ()
  "Stop the preview server when the xwidget preview buffer is killed."
  (when mdx-xwidget-preview-kill-server-on-preview-kill
    (mdx-xwidget-preview-stop)))

(defun mdx-xwidget-preview--kill-buffer ()
  "Clean up preview resources when the source buffer is killed."
  (when mdx-xwidget-preview--live-edit-timer
    (cancel-timer mdx-xwidget-preview--live-edit-timer)
    (setq mdx-xwidget-preview--live-edit-timer nil))
  (when mdx-xwidget-preview-kill-server-on-buffer-kill
    (mdx-xwidget-preview-stop)))

;;;###autoload
(define-minor-mode mdx-xwidget-preview-mode
  "Minor mode for live MDX preview through xwidgets."
  :lighter " MDX↗"
  (if mdx-xwidget-preview-mode
      (progn
        (add-hook 'after-change-functions #'mdx-xwidget-preview--after-change nil t)
        (add-hook 'after-save-hook #'mdx-xwidget-preview--after-save nil t)
        (add-hook 'kill-buffer-hook #'mdx-xwidget-preview--kill-buffer nil t)
        (add-hook 'post-command-hook #'mdx-xwidget-preview-highlight-current-line nil t)
        (mdx-xwidget-preview-send-buffer))
    (remove-hook 'after-change-functions #'mdx-xwidget-preview--after-change t)
    (remove-hook 'after-save-hook #'mdx-xwidget-preview--after-save t)
    (remove-hook 'kill-buffer-hook #'mdx-xwidget-preview--kill-buffer t)
    (remove-hook 'post-command-hook #'mdx-xwidget-preview-highlight-current-line t)
    (when mdx-xwidget-preview--live-edit-timer
      (cancel-timer mdx-xwidget-preview--live-edit-timer)
      (setq mdx-xwidget-preview--live-edit-timer nil))))

(provide 'mdx-xwidget-preview)
;;; mdx-xwidget-preview.el ends here
