;; -*- lexical-binding: t; no-byte-compile: t; -*-
;; Only jump to errors, skip warnings
(setq flycheck-navigation-minimum-level 'error)

;;; $DOOMDIR/config.el

;;; Identity
(setq user-full-name "Mark Eibes"
      user-mail-address "mark.eibes@wolt.com")

;;; Theme & fonts
(add-to-list 'custom-theme-load-path (expand-file-name "themes/" doom-user-dir))
(setq doom-theme 'doom-espresso)

;;; Toggle light/dark theme — SPC t t
(defvar my/light-theme 'doom-espresso
  "Light theme to toggle to.")
(defvar my/dark-theme 'doom-wilmersdorf
  "Dark theme to toggle back to.")
(defun my/toggle-theme ()
  "Toggle between the dark and light theme."
  (interactive)
  (let ((next (if (eq (car custom-enabled-themes) my/light-theme)
                  my/dark-theme
                my/light-theme)))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme next t)))
(map! :leader :desc "Toggle light/dark theme" "t t" #'my/toggle-theme)

;;; modus-themes refinements
(setq modus-themes-bold-constructs t
      modus-themes-italic-constructs t
      modus-themes-prompts '(italic bold)
      modus-themes-org-blocks 'gray-background)

(setq doom-font              (font-spec :family "Berkeley Mono" :size 14)
      doom-symbol-font       (font-spec :family "Berkeley Mono" :size 14)
      doom-variable-pitch-font (font-spec :family "Inter Variable" :size 14))
(setq-default line-spacing 0.15)
;;; Berkeley Mono lacks U+2713/2717 (✓ ✗) and other dingbat codepoints, so macOS
;;; falls back to Apple Color Emoji and renders them as color emoji.  Bind only
;;; those ranges to JetBrains Mono (same advance width as Berkeley Mono, so cells
;;; stay aligned) so the fallback never reaches the emoji font.  Narrow on
;;; purpose: box-drawing / arrows / geometric shapes are left to the macOS
;;; default so cross-font metric drift can't warp table borders.
(defun my/text-glyph-fallbacks ()
  "Route dingbat codepoints missing from Berkeley Mono to JetBrains Mono."
  (dolist (fontset (list (frame-parameter nil 'font)
                         "fontset-default" "fontset-startup"))
    (when fontset
      (set-fontset-font fontset '(#x2600 . #x26FF) ; misc symbols (☑ etc.)
                        (font-spec :family "JetBrains Mono"))
      (set-fontset-font fontset '(#x2700 . #x27BF) ; dingbats — ✓ ✗ ✦ ✧
                        (font-spec :family "JetBrains Mono"))
      (set-fontset-font fontset '(#x2900 . #x297F) ; supp arrows-B — ⧗ hourglass
                        (font-spec :family "PragmataPro Mono")))))
(my/text-glyph-fallbacks)
(add-hook 'after-make-frame-functions
          (lambda (frame)
            (with-selected-frame frame (my/text-glyph-fallbacks))))

;;; Buffer tabs
(use-package! centaur-tabs
  :demand t
  :init
  (setq centaur-tabs-style "box"
        centaur-tabs-height 28
        centaur-tabs-set-icons t
        centaur-tabs-icon-type 'nerd-icons
        centaur-tabs-plain-icons t
        centaur-tabs-gray-out-icons 'buffer
        centaur-tabs-set-bar 'under
        centaur-tabs-set-close-button nil
        centaur-tabs-show-new-tab-button nil
        centaur-tabs-set-modified-marker t
        centaur-tabs-modified-marker "●︎"
        x-underline-at-descent-line t
        centaur-tabs-excluded-prefixes
        '("*epc" "*helm" "*Helm" " *which" "*Compile-Log*"
          "*Choices" "*Process" "*Calc" "*lsp" "*LSP" "*company"
          "*Flycheck" "*Ediff" "*ediff" "*tramp" " *Mini"
          "*straight" " *temp"
          ;; — extra junk that piled up in tabs —
          "*backlinks*" "*doom*" "*scratch*" "*Messages*"
          "*server*" "*Echo Area" " *nova-vertico"
          "*diff-hl" " *diff-hl" "*code-conversion"
          " *code-conversion" " *work" "acp-client-stderr"))
  :config
  (custom-set-faces!
    `(centaur-tabs-default
      :background ,(doom-color 'base2)
      :foreground ,(doom-color 'base2))
    `(centaur-tabs-selected
      :background ,(doom-color 'bg)
      :foreground ,(doom-color 'blue)
      :family "Inter Variable"
      :height 0.75
      :weight bold
      :underline (:color ,(doom-color 'blue) :style line))
    `(centaur-tabs-selected-modified
      :background ,(doom-color 'bg)
      :foreground ,(doom-color 'blue)
      :family "Inter Variable"
      :height 0.75
      :weight bold
      :underline (:color ,(doom-color 'blue) :style line))
    `(centaur-tabs-unselected
      :background ,(doom-color 'base2)
      :foreground ,(doom-color 'base6)
      :family "Inter Variable"
      :height 0.75)
    `(centaur-tabs-unselected-modified
      :background ,(doom-color 'base2)
      :foreground ,(doom-color 'base6)
      :family "Inter Variable"
      :height 0.75)
    `(centaur-tabs-active-bar-face
      :background ,(doom-color 'blue)))
  ;; centaur-tabs only hides the *tab bar* for excluded-prefixes buffers;
  ;; it does NOT remove them from the tabset, so they still show as tabs
  ;; when you're in another buffer.  Override the buffer-list function to
  ;; actually filter them out of the tab set.
  (setq centaur-tabs-buffer-list-function
        (lambda ()
          (seq-filter
           (lambda (b)
             (and (buffer-live-p b)
                  (let ((name (buffer-name b)))
                    (and (or (eq (current-buffer) b)
                             (buffer-file-name b)
                             (not (char-equal ?\  (aref name 0))))
                         (or (eq (current-buffer) b)
                             (not (cl-dolist (prefix centaur-tabs-excluded-prefixes)
                                    (when (string-prefix-p prefix name)
                                      (cl-return t))))))))
           (buffer-list)))))
  (centaur-tabs-mode 1)
  (centaur-tabs-separator-reset-cache)
  (centaur-tabs-select-separator-style centaur-tabs-style)
  (setq centaur-tabs-background-color (doom-color 'base2))
  (centaur-tabs-headline-match)
  (map! "C-<prior>" #'centaur-tabs-backward
        "C-<next>" #'centaur-tabs-forward))

;;; Close buffer on cmd+w — kills the buffer, keeps the window.
;;; Prompts "yes or no" only for modified file-visiting buffers (C-level
;;; check in kill-buffer); non-file buffers (*scratch*, *pi*, etc.) die
;;; silently.  Doom's advice on kill-current-buffer switches to a
;;; fallback buffer so the window stays populated.  centaur-tabs
;;; removes the tab automatically when the buffer dies.
(map! "s-w" #'kill-current-buffer)

;;; Window dividers
(setq window-divider-default-right-width 1
      window-divider-default-bottom-width 1
      window-divider-default-places t)
(custom-set-faces!
  `(window-divider :foreground ,(doom-color 'base2))
  `(window-divider-first-pixel :foreground ,(doom-color 'base2))
  `(window-divider-last-pixel :foreground ,(doom-color 'base2)))
(window-divider-mode 1)

;;; Folding — use a clean ellipsis instead of the ugly [...] default
(setq +fold-ellipsis " … ")

;;; Face overrides
(custom-set-faces!
  ;; UI chrome — fixed 12pt Berkeley Mono
  '(mode-line          :height 120 :family "Berkeley Mono")
  '(mode-line-inactive :height 120 :family "Berkeley Mono")
  '(minibuffer-prompt  :family "Berkeley Mono")
  ;; Line numbers
  '(line-number              :height 0.75 :family "Berkeley Mono")
  '(line-number-current-line :height 0.75 :family "Berkeley Mono")
  ;; Treemacs
  '(treemacs-root-face            :height 0.93 :family "Inter Variable")
  '(treemacs-directory-face       :height 0.93 :family "Inter Variable")
  '(treemacs-file-face            :height 0.93 :family "Inter Variable")
  '(treemacs-tags-face            :height 0.93 :family "Inter Variable")
  '(treemacs-git-ignored-face     :height 0.93 :family "Inter Variable")
  '(treemacs-git-untracked-face   :height 0.93 :family "Inter Variable")
  ;; Which-key — absolute height so tab-stop widths match text size
  '(which-key-key-face                  :height 110 :family "Berkeley Mono")
  '(which-key-command-description-face  :height 110 :family "Berkeley Mono")
  '(which-key-group-description-face    :height 110 :family "Berkeley Mono")
  '(which-key-separator-face            :height 110 :family "Berkeley Mono")
  '(which-key-special-key-face          :height 110 :family "Berkeley Mono")
  ;; Marginalia — dim annotation text
  '(marginalia-date          :height 140 :family "Berkeley Mono" :foreground "#858392")
  '(marginalia-size          :height 140 :family "Berkeley Mono" :foreground "#858392")
  '(marginalia-type          :height 140 :family "Berkeley Mono" :foreground "#858392")
  '(marginalia-key           :height 140 :family "Berkeley Mono" :foreground "#858392")
  '(marginalia-documentation :height 140 :family "Berkeley Mono" :foreground "#ECEBF0")
  ;; Compilation / flycheck
  '(compilation-info               :height 120 :family "Berkeley Mono")
  '(compilation-error              :height 120 :family "Berkeley Mono")
  '(compilation-warning            :height 120 :family "Berkeley Mono")
  '(flycheck-error-list-filename   :height 120 :family "Berkeley Mono")
  '(messages-buffer-face           :height 110 :family "Berkeley Mono")
  ;; Completion popups
  '(corfu-default        :height 0.85)
  '(company-tooltip      :height 0.85)
  ;; Dired / solaire — keep Berkeley Mono everywhere
  '(dired-directory    :family "Berkeley Mono")
  '(solaire-default-face :family "Berkeley Mono")
  ;; Shadow/annotations contrast fix
  `(shadow :foreground ,(doom-color 'base6))
  '(completions-annotations :inherit nil :foreground nil)
  '(file-name-shadow        :inherit nil :foreground nil))

;;; SVG pill renderer — reusable for fold indicators, labels, icons, etc.
;;; Emacs face :box can't do rounded corners, so we render SVG images.

(defun my/svg-theme-tint ()
  "Return (FILL . FG) colors — a 20% tint of the bg, theme-aware.
FILL is darker on light themes, lighter on dark themes.
FG is the comment-face color."
  (let* ((bg  (or (ignore-errors (face-background 'default))
                  (frame-parameter nil 'background-color)
                  "#000000"))
         (rgb (ignore-errors (color-name-to-rgb bg)))
         (light-p (and rgb
                       (> (+ (* 0.2126 (nth 0 rgb))
                             (* 0.7152 (nth 1 rgb))
                             (* 0.0722 (nth 2 rgb)))
                          0.5)))
         (fill (if light-p (doom-darken bg 0.20) (doom-lighten bg 0.20)))
         (fg   (or (face-foreground 'font-lock-comment-face nil t)
                   (if light-p "#505050" "#a0a0a0"))))
    (cons fill fg)))

(cl-defun my/svg-pill (&key text path dots fill fg height pad-x icon-scale margin)
  "Return an SVG image spec for a rounded pill.

One of TEXT (a string), PATH (SVG path data, 15×15), or DOTS (count of
horizontal dots) can be supplied.  All visual params are optional:
  FILL        — background color (default: theme-aware 20% tint)
  FG          — foreground color (default: comment face)
  HEIGHT      — pixel height (default: 2/3 of font height)
  PAD-X       — horizontal padding inside pill, in char-widths (default: 1)
  ICON-SCALE  — multiply icon/path size relative to pill height (default: 1.0)
  MARGIN      — transparent space outside pill, in char-widths (default: 0)"
  (require 'svg)
  (let* ((char-h (default-font-height))
         (char-w (default-font-width))
         (h      (or height (/ (* char-h 2) 3)))
         (px     (* (or pad-x 1) char-w))
         (mx     (* (or margin 0) char-w))
         (c      (my/svg-theme-tint))
         (fill   (or fill (car c)))
         (fg     (or fg   (cdr c)))
         (svg    nil)
         (w      0))
    (cond
     ;; Dots — draw N circles, compact and centered
     (dots
      (let* ((r    (/ h 7.0))              ; dot radius
             (gap  (/ h 4.0))             ; gap between dots
             (span (+ (* dots (* 2 r)) (* (1- dots) gap))) ; total dot width
             (w    (+ span (* 2 px))))
        (setq svg (svg-create (+ w (* 2 mx)) h))
        (svg-rectangle svg mx 0 w h :rx (/ h 2) :ry (/ h 2) :fill fill)
        (dotimes (i dots)
          (let ((cx (+ mx px r (* i (+ (* 2 r) gap)))))
            (svg-circle svg cx (/ h 2) r :fill fg)))))
     ;; Icon path — scale a 15×15 path around its center, then position
     (path
      (let* ((s      (* (/ h 15.0) (or icon-scale 1.0)))
             (icon-w (* 15 s)))
        (setq w (+ icon-w (* 2 px))
              svg (svg-create (+ w (* 2 mx)) h))
        (svg-rectangle svg mx 0 w h :rx (/ h 2) :ry (/ h 2) :fill fill)
        ;; Scale around icon center (7.5, 7.5), translate to pill center
        (svg-node svg 'path
                  :d path :fill fg
                  :transform (format "translate(%f,%f) scale(%f) translate(%f,%f)"
                                     (+ mx px (/ icon-w 2)) (/ h 2) s -7.5 -7.5))))
     ;; Text label — render with SVG text, centered
     (text
      (let* ((font   (or (face-attribute 'default :family) "monospace"))
             (fs     (floor (* h 0.75)))
             (tw     (* (length text) char-w)))
        (setq w (+ tw (* 2 px))
              svg (svg-create (+ w (* 2 mx)) h))
        (svg-rectangle svg mx 0 w h :rx (/ h 2) :ry (/ h 2) :fill fill)
        (svg-text svg text
                  :x (+ mx (/ w 2)) :y (/ h 2)
                  :fill fg :font-family font :font-size fs
                  :text-anchor "middle" :dominant-baseline "middle"))))
    (svg-image svg :ascent 'center :mask nil)))

;;; Fold indicator — three-dot pill
(defvar my/fold-dots-path
  "M3.625 7.5C3.625 8.12132 3.12132 8.625 2.5 8.625C1.87868 8.625 1.375 8.12132 1.375 7.5C1.375 6.87868 1.87868 6.375 2.5 6.375C3.12132 6.375 3.625 6.87868 3.625 7.5ZM8.625 7.5C8.625 8.12132 8.12132 8.625 7.5 8.625C6.87868 8.625 6.375 8.12132 6.375 7.5C6.375 6.87868 6.87868 6.375 7.5 6.375C8.12132 6.375 8.625 6.87868 8.625 7.5ZM12.5 8.625C13.1213 8.625 13.625 8.12132 13.625 7.5C13.625 6.87868 13.1213 6.375 12.5 6.375C11.8787 6.375 11.375 6.87868 11.375 7.5C11.375 8.12132 11.8787 8.625 12.5 8.625Z"
  "SVG path data for three horizontal dots (15×15 icon).")

(defun my/fold-pill-image (&optional _text)
  "Return an SVG image spec for the fold indicator (three-dot pill)."
  (my/svg-pill :dots 3 :pad-x 0.5 :margin 0.1))

(defun my/fold-pill-mouse-toggle (event)
  "Toggle the fold at the clicked position."
  (interactive "e")
  (mouse-set-point event)
  (condition-case nil
      (hs-toggle-hiding)
    (error nil)))

(defun my/fold-pill-ret-toggle ()
  "Toggle the fold at point."
  (interactive)
  (condition-case nil
      (hs-toggle-hiding)
    (error nil)))

(defvar my/fold-pill-keymap
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1]      #'my/fold-pill-mouse-toggle)
    (define-key map [down-mouse-1] #'my/fold-pill-mouse-toggle)
    (define-key map (kbd "RET")    #'my/fold-pill-ret-toggle)
    map)
  "Keymap for fold pill overlays — click or RET to toggle.")

(defun my/+fold-hideshow-set-up-overlay-fn (ov)
  "Like the original, but display an SVG rounded pill instead of a text box."
  (when (eq 'code (overlay-get ov 'hs))
    (when (featurep 'vimish-fold)
      (overlay-put ov 'before-string
                   (propertize "…" 'display
                               (list vimish-fold-indication-mode
                                     'empty-line
                                     'vimish-fold-fringe))))
    (overlay-put ov 'display (my/fold-pill-image))
    (overlay-put ov 'mouse-face 'highlight)
    (overlay-put ov 'keymap my/fold-pill-keymap)
    (overlay-put ov 'help-echo "mouse-1: toggle fold")))

(with-eval-after-load 'hideshow
  (advice-add '+fold-hideshow-set-up-overlay-fn :override
              #'my/+fold-hideshow-set-up-overlay-fn))

;; Org ellipsis — keep it clean (no box, just a dim char)
(custom-set-faces!
  '(org-ellipsis :inherit shadow :underline nil :box nil :background nil))

;; Markdown source typography
(custom-set-faces!
  '(markdown-header-face-1 :height 1.75 :weight extra-bold :family "Tiempos Fine")
  '(markdown-header-face-2 :height 1.45 :weight bold       :family "Tiempos Fine")
  '(markdown-header-face-3 :height 1.25 :weight semi-bold  :family "Tiempos Fine")
  '(markdown-header-face-4 :height 1.1  :weight semi-bold  :family "Tiempos Fine")
  '(markdown-header-face-5 :height 1.05                    :family "Tiempos Fine")
  '(markdown-header-face-6 :height 1.0                     :family "Tiempos Fine")
  `(markdown-code-face        :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  `(markdown-inline-code-face :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  `(markdown-pre-face         :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  '(markdown-markup-face      :height 0.8)
  '(markdown-bold-face        :weight bold :foreground nil))

(defun my/markdown-compose-list-marker (limit)
  "Render Markdown list markers as a floral glyph when markup is hidden."
  (when (and (bound-and-true-p markdown-hide-markup)
             (re-search-forward "^\\([[:space:]]*\\)\\([-*+]\\)\\([[:space:]]\\)" limit t))
    (compose-region (match-beginning 2) (match-end 2) "❧")
    t))

(defun my/markdown-compose-table-delimiter (limit)
  "Render Markdown table delimiters more quietly when markup is hidden."
  (when (and (bound-and-true-p markdown-hide-markup)
             (re-search-forward "[|:-]" limit t)
             (save-excursion
               (goto-char (match-beginning 0))
               (markdown-table-at-point-p)))
    (let* ((separator-line (save-excursion
                             (goto-char (match-beginning 0))
                             (markdown-table-hline-at-point-p)))
           (height (if separator-line 0.78 0.9))
           (glyph (if (string= (match-string 0) "|") "│" "─")))
      (put-text-property (line-beginning-position) (line-end-position) 'line-height height)
      (add-face-text-property (line-beginning-position) (line-end-position) `(:height ,height) t)
      (compose-region (match-beginning 0) (match-end 0) glyph)
      t)))


(defun my/markdown-refresh-compact-pretties (&rest _)
  "Refresh Markdown compact-view pretties."
  (when (derived-mode-p 'markdown-mode 'gfm-mode)
    (remove-overlays (point-min) (point-max) 'my/markdown-pretty t)
    (remove-text-properties (point-min) (point-max) '(composition nil display nil before-string nil after-string nil line-height nil))
    (font-lock-flush)))

(defun my/markdown-compact-pretties ()
  "Use nicer glyphs in markup-hiding view."
  (let ((keywords '((my/markdown-compose-list-marker)
                    (my/markdown-compose-table-delimiter))))
    (font-lock-remove-keywords nil keywords)
    (font-lock-add-keywords nil keywords 'append)
    (font-lock-flush)))

(defun my/markdown-compact-pretties-open-buffers (&rest _)
  "Reinstall Markdown pretties in open Markdown buffers."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'markdown-mode 'gfm-mode)
        (my/markdown-compact-pretties)
        (my/markdown-refresh-compact-pretties)))))

(defun my/markdown-format-tables ()
  "Format all Markdown tables in the current buffer before saving."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (while (re-search-forward markdown-table-line-regexp nil t)
        (when (markdown-table-at-point-p)
          (markdown-table-align)
          (goto-char (markdown-table-end)))))))

(defun my/markdown-table-formatting ()
  "Format Markdown tables on save."
  (add-hook 'before-save-hook #'my/markdown-format-tables nil t))

(defun my/markdown-writing-width ()
  "Keep Markdown source text soft-wrapped without a narrow centered measure."
  (visual-line-mode 1))


(after! markdown-mode
  (setq markdown-list-item-bullets '("❧"))
  (defun my/markdown-toggle-inline-images-with-markup (&optional _arg)
    "Refresh compact pretties and show/hide inline images with markup hiding."
    (my/markdown-refresh-compact-pretties)
    (markdown-remove-inline-images)
    (when (bound-and-true-p markdown-hide-markup)
      (markdown-display-inline-images)))
  (advice-add #'markdown-toggle-markup-hiding
              :after #'my/markdown-toggle-inline-images-with-markup)
  (add-hook 'doom-after-reload-hook #'my/markdown-compact-pretties-open-buffers)
  ;; Follow local links with gd (goto definition)
  (set-lookup-handlers! '(markdown-mode gfm-mode)
    :definition '(markdown-follow-thing-at-point :async t)
    :file       '(markdown-follow-thing-at-point :async t)))

;;; Go to definition in a side window (gD) — after Spacemacs
(defun my/definition-other-window (identifier &optional arg)
  "Jump to definition of IDENTIFIER in a vertical (side-by-side) split.
Works with async lookup handlers by switching to the same buffer
first, then jumping."
  (interactive (list (doom-thing-at-point-or-region)
                     current-prefix-arg))
  (if (null identifier)
      (user-error "Nothing under point")
    (let ((pos (point))
          (buf (current-buffer))
          (new-win (split-window-right)))
      (select-window new-win)
      (switch-to-buffer buf)
      (goto-char pos)
      (+lookup/definition identifier arg))))

(map! :n "gD" #'my/definition-other-window)

;; Minibuffer: consistently small text including typed y/n characters
(add-hook 'minibuffer-setup-hook
          (lambda ()
            (setq-local line-spacing 2)
            (text-scale-set -1))
          90)

;; Dashboard: lock to Berkeley Mono
(add-hook '+doom-dashboard-mode-hook
          (lambda ()
            (setq-local face-remapping-alist
                        '((default :family "Berkeley Mono")
                          (solaire-default-face :family "Berkeley Mono")))))

;;; Treemacs — nerd-svg-icons theme + custom folder/file icons

(defun my/setup-treemacs-icons ()
  "Load and apply custom treemacs icons. Call interactively to hot-reload."
  (interactive)
  ;; Its aggregate data file uses broken build-relative paths; load the
  ;; flattened Straight build artifacts by feature name first.
  (dolist (feature '(nerd-svg-icons-data-ipsicon
                     nerd-svg-icons-data-pomicon
                     nerd-svg-icons-data-octicon
                     nerd-svg-icons-data-powerline
                     nerd-svg-icons-data-faicon
                     nerd-svg-icons-data-wicon
                     nerd-svg-icons-data-sucicon
                     nerd-svg-icons-data-devicon
                     nerd-svg-icons-data-codicon
                     nerd-svg-icons-data-flicon
                     nerd-svg-icons-data-mdicon))
    (require feature))
  (require 'nerd-svg-icons-treemacs-icons)
  (treemacs-load-theme "nerd-svg-icons-treemacs-icons")
  ;; Override folder icons with filled Phosphor SVG
  (treemacs-modify-theme "nerd-svg-icons-treemacs-icons"
    :icon-directory (expand-file-name "icons" doom-user-dir)
    :config
    (progn
      (treemacs-create-icon
       :file "folder-duotone.svg"
       :extensions (root-open root-closed)
       :fallback "")
      (treemacs-create-icon
       :file "folder-duotone.svg"
       :extensions (dir-open dir-closed)
       :fallback "")))
  ;; Direct ht-set! overrides (modify-theme won't overwrite existing keys)
  (let* ((theme (treemacs-current-theme))
         (gui-icons (treemacs-theme->gui-icons theme))
         (icon-dir (expand-file-name "icons" doom-user-dir))
         (make-folder-icon
          (lambda (file)
            (let ((path (expand-file-name file icon-dir)))
              (when (file-exists-p path)
                (let ((img (create-image path 'svg nil
                                         :width 20 :height 20
                                         :ascent 'center :mask 'heuristic)))
                  (concat (propertize " " 'display img) " ")))))))
    (let ((closed (funcall make-folder-icon "folder-duotone.svg"))
          (open   (funcall make-folder-icon "folder-open-fill.svg")))
      (ht-set! gui-icons 'dir-closed   closed)
      (ht-set! gui-icons 'dir-open     open)
      (ht-set! gui-icons 'root-open    open)
      (ht-set! gui-icons 'root-closed  closed)))
  ;; File type icons — STRING keys required
  (let* ((gui-icons (treemacs-theme->gui-icons (treemacs-current-theme)))
         (icon-dir  (expand-file-name "icons/files" doom-user-dir))
         (make-file-icon
          (lambda (filename)
            (let ((path (expand-file-name filename icon-dir)))
              (when (file-exists-p path)
                (let ((img (create-image path 'svg nil
                                         :width 20 :height 20
                                         :ascent 'center :mask 'heuristic)))
                  (concat (propertize " " 'display img) " ")))))))
    (dolist (mapping '(("go"         . "go.svg")
                       ("go-test"    . "go-test.svg")
                       ("proto"      . "proto.svg")
                       ("pb"         . "pb.svg")
                       ("yaml"       . "yaml.svg")
                       ("yml"        . "yml.svg")
                       ("json"       . "json.svg")
                       ("md"         . "md.svg")
                       ("el"         . "el.svg")
                       ("py"         . "py.svg")
                       ("ts"         . "ts.svg")
                       ("js"         . "js.svg")
                       ("sh"         . "sh.svg")
                       ("bash"       . "bash.svg")
                       ("sql"        . "sql.svg")
                       ("toml"       . "toml.svg")
                       ("lock"       . "lock.svg")
                       ("mod"        . "mod.svg")
                       ("sum"        . "sum.svg")
                       ("dockerfile" . "dockerfile.svg")
                       ("bazel"      . "bazel.svg")
                       ("bzl"        . "bzl.svg")
                       ("kt"         . "kotlin.svg")
                       ("java"       . "java.svg")
                       ("scala"      . "scala.svg")
                       ("rs"         . "rs.svg")
                       ("txt"        . "txt.svg")
                       ("xml"        . "xml.svg")
                       ("html"       . "html.svg")
                       ("css"        . "css.svg")
                       ("svg"        . "svg.svg")
                       ("png"        . "png.svg")
                       ("jpg"        . "jpg.svg")
                       ("gif"        . "gif.svg")
                       ("pdf"        . "pdf.svg")
                       ("rb"         . "rb.svg")
                       ("lua"        . "lua.svg")
                       ("php"        . "php.svg")
                       ("swift"      . "swift.svg")
                       ("cs"         . "cs.svg")
                       ("cpp"        . "cpp.svg")
                       ("c"          . "c.svg")
                       ("h"          . "h.svg")
                       ("vue"        . "vue.svg")
                       ("graphql"    . "graphql.svg")
                       ;; Filename-based (full lowercase filename)
                       ("codeowners" . "codeowners.svg")
                       ("makefile"   . "makefile.svg")
                       ("workspace"  . "workspace.svg")
                       ("license"    . "license.svg")
                       ("readme"     . "readme.svg")
                       ("gitignore"  . "gitignore.svg")
                       ("env"        . "env.svg")
                       ;; Additional types from codebase
                       ("txtpb"      . "txtpb.svg")
                       ("textproto"  . "textproto.svg")
                       ("tmpl"       . "tmpl.svg")
                       ("tsx"        . "tsx.svg")
                       ("mdx"        . "mdx.svg")
                       ("csv"        . "csv.svg")
                       ("ini"        . "ini.svg")
                       ("conf"       . "conf.svg")
                       ("pkl"        . "pkl.svg")
                       ("bats"       . "bats.svg")
                       ("jsonl"      . "jsonl.svg")
                       ("excalidraw" . "excalidraw.svg")
                       ;; Dotfile/config overrides (nerd-svg-icons shows gear icons)
                       (".bazelrc"        . "conf.svg")
                       (".bazelignore"    . "conf.svg")
                       (".bazelversion"   . "conf.svg")
                       (".editorconfig"   . "conf.svg")
                       (".gitattributes"  . "conf.svg")
                       (".gitmodules"     . "conf.svg")
                       (".cursorignore"   . "conf.svg")
                       (".dockerignore"   . "conf.svg")
                       (".npmrc"          . "conf.svg")
                       (".nvmrc"          . "conf.svg")
                       (".prettierrc"     . "conf.svg")
                       (".eslintrc"       . "conf.svg")))
      (when-let ((icon (funcall make-file-icon (cdr mapping))))
        (ht-set! gui-icons (car mapping) icon))))
  ;; Override fallback icon (used for unknown file types)
  (let* ((icon-dir (expand-file-name "icons/files" doom-user-dir))
         (path (expand-file-name "file.svg" icon-dir)))
    (when (file-exists-p path)
      (let ((img (create-image path 'svg nil
                               :width 20 :height 20
                               :ascent 'center :mask 'heuristic)))
        (setq treemacs-icon-fallback (concat (propertize " " 'display img) " ")))))
  (treemacs-resize-icons 20)
  (clear-image-cache t)
  ;; Keep Treemacs scoped to the project owning the selected file, then reveal
  ;; that file within the project. Icon refreshes must not replace its workspace.
  (treemacs-project-follow-mode 1)
  (treemacs-follow-mode 1))

(add-hook 'server-after-make-frame-hook #'my/setup-treemacs-icons)
(when (display-graphic-p)
  (my/setup-treemacs-icons))

;;; Misc UI
(pixel-scroll-precision-mode 1)
(setq display-line-numbers-type t
      display-line-numbers-width 4)
(add-hook 'dired-mode-hook #'dired-hide-details-mode)
(add-to-list 'auto-mode-alist '("\\.mdx\\'" . markdown-mode))
(use-package! markdown-xwidget-preview
  :demand t
  :commands (markdown-xwidget-preview-mode
             markdown-xwidget-preview-open-beside
             markdown-xwidget-preview-reload
             markdown-xwidget-preview-restart
             markdown-xwidget-preview-start
             markdown-xwidget-preview-stop)
  :config
  (markdown-xwidget-preview-setup))
(add-hook 'markdown-mode-hook #'my/markdown-compact-pretties)
(add-hook 'markdown-mode-hook #'my/markdown-table-formatting)
(add-hook 'markdown-mode-hook #'my/markdown-writing-width)
(add-hook 'gfm-mode-hook #'my/markdown-compact-pretties)
(add-hook 'gfm-mode-hook #'my/markdown-table-formatting)
(add-hook 'gfm-mode-hook #'my/markdown-writing-width)

;;; Obsidian vault — Markdown wiki links, note lookup, and backlinks
(use-package! obsidian
  :after markdown-mode
  :custom
  (obsidian-directory
   "/Users/mark/Library/Mobile Documents/iCloud~md~obsidian/Documents/Marks Vault")
  (markdown-enable-wiki-links t)
  :config
  (global-obsidian-mode 1)
  (obsidian-backlinks-mode 1)
  (defun my/obsidian-unlock-backlinks-width (&rest _)
    "Allow mouse resizing of the Obsidian backlinks side window."
    (when-let ((buffer (get-buffer obsidian-backlinks-buffer-name)))
      (with-current-buffer buffer
        (setq-local window-size-fixed nil))))
  (advice-add 'obsidian-open-backlinks-panel
              :after #'my/obsidian-unlock-backlinks-width)
  (my/obsidian-unlock-backlinks-width)
  (map! :leader
        (:prefix ("n r" . "Obsidian")
         :desc "Find note" "f" #'obsidian-jump
         :desc "Create note" "n" #'obsidian-capture
         :desc "Insert wiki link" "i" #'obsidian-insert-wikilink
         :desc "Follow link" "o" #'obsidian-follow-link-at-point
         :desc "Backlinks" "b" #'obsidian-backlink-jump
         :desc "Daily note" "d" #'obsidian-daily-note
         :desc "Go back" "p" #'obsidian-jump-back)))

;;; Which-key — force monospace in the popup buffer so column padding math is correct
(after! which-key
  (setq which-key-max-description-length 40)
  (add-hook 'which-key-init-buffer-hook
            (lambda ()
              (setq-local line-spacing 3)
              (buffer-face-set '(:family "Berkeley Mono" :height 110)))))

;;; Marginalia — hide file permissions/size/date in file picker
(after! marginalia
  (setq marginalia-annotators
        (mapcar (lambda (entry)
                  (if (memq (car entry) '(file project-file))
                      (list (car entry) 'none)
                    entry))
                marginalia-annotators)))

;;; nerd-icons in vertico completion (file type icons in picker)
(use-package! nerd-icons-completion
  :after marginalia
  :config
  (nerd-icons-completion-mode)
  (add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup))

;;; Nova child frames for Vertico
(defun my/nova-color (color fallback)
  "Return Doom COLOR or FALLBACK."
  (or (ignore-errors (doom-color color)) fallback))

(defun my/nova-setup-colors ()
  "Apply the current theme colors to Nova frames."
  (setq nova-border-size 1
        nova-radius-x 12
        nova-radius-y 12
        nova-min-height 1
        nova-background-color (my/nova-color 'bg-alt (face-attribute 'default :background nil t))
        nova-border-color (my/nova-color 'base4 "#cccccc")
        nova-title-color (my/nova-color 'fg (face-attribute 'default :foreground nil t))
        nova-title-background-color (my/nova-color 'bg-alt (face-attribute 'default :background nil t))))

(defun my/enable-nova-completion ()
  "Enable Nova rounded child frames for completion in graphical frames."
  (when (display-graphic-p)
    (require 'nova)
    (my/nova-setup-colors)
    (when (featurep 'vertico)
      (require 'nova-vertico)
      (setq nova-vertico-depth-2-max-width 120
            nova-vertico-deep-depth-max-width 120)
      (nova-vertico-mode 1))))

(defun my/enable-nova-completion-in-frame (frame)
  "Enable Nova completion after creating graphical FRAME."
  (with-selected-frame frame
    (my/enable-nova-completion)))

(use-package! nova
  :defer t
  :init
  (add-hook 'after-init-hook #'my/enable-nova-completion)
  (add-hook 'server-after-make-frame-hook #'my/enable-nova-completion)
  (add-hook 'after-make-frame-functions #'my/enable-nova-completion-in-frame)
  (with-eval-after-load 'vertico
    (my/enable-nova-completion))
  :config
  (my/nova-setup-colors))

;;; Daemon
(add-hook 'server-after-make-frame-hook #'raise-frame)
(require 'server)
(unless (server-running-p) (server-start))

(defvar my/--reopen-after-restart-file
  (expand-file-name "restart-buffers" (or (bound-and-true-p doom-profile-state-dir)
                                          user-emacs-directory))
  "Fixed path holding the list of (file . line) to reopen after daemon restart.")

(defun my/--reopen-after-restart ()
  "Reopen files saved before restart, then remove self from the hook.
The most recently visited file is focused last."
  (when (file-exists-p my/--reopen-after-restart-file)
    (let ((data (with-temp-buffer
                  (insert-file-contents my/--reopen-after-restart-file)
                  (read (current-buffer)))))
      (delete-file my/--reopen-after-restart-file)
      (remove-hook 'server-after-make-frame-hook #'my/--reopen-after-restart)
      (when (consp data)
        (run-with-timer
         0.5 nil
         (lambda ()
           (let ((focused nil))
             (dolist (entry (nreverse data))
               (let ((file (car entry))
                     (line (or (cdr entry) 1)))
                 (when (and file (file-exists-p file))
                   (with-current-buffer (find-file-noselect file)
                     (goto-char (point-min))
                     (forward-line (1- line))
                     (setq focused t)))))
             (when focused
               (switch-to-buffer (other-buffer (current-buffer) t))))))))))

(defun my/restart-emacs-daemon ()
  "Restart the Emacs daemon, reopening all file-visiting buffers in the new frame."
  (interactive)
  (my/validate-config-parens) ; abort if config.el is unbalanced — don't kill the daemon on a broken load
  (let* ((buffers (delete nil
                          (mapcar (lambda (buf)
                                    (let ((file (buffer-file-name buf)))
                                      (when (and file (file-exists-p file))
                                        (with-current-buffer buf
                                          (cons file (line-number-at-pos (point)))))))
                                  (buffer-list)))))
    (with-temp-file my/--reopen-after-restart-file
      (prin1 buffers (current-buffer)))
    (add-hook 'server-after-make-frame-hook #'my/--reopen-after-restart)
    ;; Write a restart script that starts a new daemon and polls emacsclient
    ;; until it accepts a frame. The script must be fully detached from Emacs's
    ;; process session so it survives kill-emacs (which tears down the whole
    ;; session — nohup alone is NOT enough, as it only ignores SIGHUP).
    ;; On macOS, `launchctl submit` reparents the job to launchd (PID 1) with no
    ;; plist file and no per-machine setup. On Linux, `setsid` starts a new
    ;; session. Both are standard system tools available by default.
    (let ((script (make-temp-file "emacs-restart-"))
          (label "com.user.emacs-restart")
          (emacs-bin (executable-find "emacs"))
          (emacsclient-bin (executable-find "emacsclient")))
      (with-temp-file script
        (insert "#!/bin/sh\n"
                "exec </dev/null >/tmp/emacs-restart.log 2>&1\n"
                ;; Wait for the old daemon to die and release the server
                ;; socket.  (kill-emacs t) skips the confirmation prompt
                ;; that would hang a --bg-daemon with no terminal, but
                ;; shutdown hooks (saving buffers, stopping LSP servers)
                ;; still take a moment.  Polling avoids a fixed sleep.
                "for j in $(seq 1 15); do\n"
                "  " (format "%s" emacsclient-bin) " -e '(+ 1 1)' >/dev/null 2>&1 || break\n"
                "  sleep 1\n"
                "done\n"
                (format "%s --daemon\n" emacs-bin)
                "i=0\n"
                "while [ $i -lt 30 ]; do\n"
                "  if " (format "%s" emacsclient-bin) " -e '(+ 1 1)' >/dev/null 2>&1; then\n"
                "    " (format "%s -n -c; exit 0\n" emacsclient-bin)
                "  fi\n"
                "  sleep 1\n"
                "  i=$((i + 1))\n"
                "done\n"))
      (set-file-modes script #o755)
      (if (eq system-type 'darwin)
          ;; launchctl submit runs the job under launchd, fully detached.
          ;; Remove any stale job first, then submit (returns immediately).
          (progn
            (call-process "launchctl" nil nil nil "remove" label)
            (call-process "launchctl" nil nil nil
                          "submit" "-l" label
                          "-o" "/tmp/emacs-restart.log"
                          "-e" "/tmp/emacs-restart.log" "--" script))
        ;; Linux: setsid starts a new session, fully detached.
        (start-process "emacs-restart" nil "setsid" script))
      (kill-emacs t))))
(map! :leader :desc "Restart Emacs daemon" "q r" #'my/restart-emacs-daemon)

;; On daemon startup, check if there are buffers to reopen from a previous restart.
;; This runs in the NEW daemon — the `add-hook' above only ran in the old one.
(add-hook 'after-init-hook
          (lambda ()
            (when (and (file-exists-p my/--reopen-after-restart-file)
                       (daemonp))
              (add-hook 'server-after-make-frame-hook #'my/--reopen-after-restart))))

;;; Magit
(after! magit
  (remove-hook 'magit-status-sections-hook #'magit-insert-unpushed-to-pushremote)
  (remove-hook 'magit-status-sections-hook #'magit-insert-unpushed-to-upstream-or-recent)
  (remove-hook 'magit-status-sections-hook #'magit-insert-unpulled-from-pushremote)
  (remove-hook 'magit-status-sections-hook #'magit-insert-unpulled-from-upstream)
  (setq magit-auto-revert-mode nil)
  (add-hook 'magit-status-mode-hook
            (lambda ()
              (when (string-prefix-p "/Users/mark/code/pedregal"
                                     (expand-file-name default-directory))
                (setq-local magit-status-headers-hook
                            (remove #'magit-insert-tags-header
                                    magit-status-headers-hook))
                (setq-local magit-status-sections-hook
                            (remove #'magit-insert-untracked-files
                                    magit-status-sections-hook))))))

(use-package! magit-delta
  :after magit
  :config
  (magit-delta-mode +1))

(after! code-review
  ;; Reuse Forge's ghub auth token (i-am-the-slime^forge in ~/.authinfo)
  (setq code-review-auth-login-marker 'forge))

(after! forge
  ;; Auto-pull forge topics when opening magit-status. Throttled to once
  ;; per 5 minutes per repo. In selective mode (which we set for large
  ;; repos) this only fetches repo metadata, not all 4000+ PRs.
  (defun my/forge-maybe-pull ()
    "Pull forge data for the current tracked repo, throttled to 5 min."
    (when-let ((repo (forge-get-repository :tracked?)))
      (let ((last-pull (oref repo updated))
            (now (current-time)))
        (when (or (null last-pull)
                  (time-less-p
                   (time-add last-pull (seconds-to-time 300))
                   now))
          (forge--pull repo)))))
  (add-hook 'magit-status-mode-hook #'my/forge-maybe-pull))


;;; Magit review mode — open file with sugar, dim unchanged regions
(defvar-local my/review-overlays nil)

(defun my/review-clear ()
  "Remove review dimming from the current buffer."
  (interactive)
  (mapc #'delete-overlay my/review-overlays)
  (setq my/review-overlays nil))

(defun my/merge-line-ranges (ranges)
  "Merge overlapping (start . end) line ranges."
  (when ranges
    (let* ((sorted (sort (mapcar #'copy-sequence ranges)
                         (lambda (a b) (< (car a) (car b)))))
           (result (list (car sorted))))
      (dolist (r (cdr sorted))
        (if (<= (car r) (1+ (cdar result)))
            (setcdr (car result) (max (cdar result) (cdr r)))
          (push r result)))
      (nreverse result))))

(defun my/magit-hunk-line-ranges ()
  "Return new-file (start . end) line ranges for the file section at point."
  (let* ((section (magit-current-section))
         (file-sec (cl-loop for s = section then (oref s parent)
                            while s
                            when (eq (oref s type) 'file) return s))
         (beg (if file-sec (oref file-sec start) (point-min)))
         (end (if file-sec (oref file-sec end)   (point-max)))
         ranges)
    (save-excursion
      (goto-char beg)
      (while (re-search-forward
              "^@@ -[0-9]+\\(?:,[0-9]+\\)? \\+\\([0-9]+\\)\\(?:,\\([0-9]+\\)\\)? @@"
              end t)
        (let* ((start (string-to-number (match-string 1)))
               (count (string-to-number (or (match-string 2) "1"))))
          (when (> count 0)
            (push (cons start (+ start count -1)) ranges)))))
    (nreverse ranges)))

(defun my/review-dim-unchanged (ranges &optional context)
  "Dim all lines in current buffer not within CONTEXT lines of any range."
  (my/review-clear)
  (when ranges
    (let* ((ctx (or context 5))
           (merged (my/merge-line-ranges
                    (mapcar (lambda (r)
                              (cons (max 1 (- (car r) ctx))
                                    (+ (cdr r) ctx)))
                            ranges)))
           (current-line 1))
      (save-excursion
        (goto-char (point-min))
        (dolist (r merged)
          (let ((gap (- (car r) current-line)))
            (when (> gap 0)
              (let ((dim-start (point)))
                (forward-line gap)
                (let ((ov (make-overlay dim-start (point))))
                  (overlay-put ov 'face 'shadow)
                  (overlay-put ov 'priority 100)
                  (push ov my/review-overlays)))
              (setq current-line (car r))))
          (let ((skip (- (cdr r) current-line -1)))
            (when (> skip 0) (forward-line skip)))
          (setq current-line (1+ (cdr r))))
        (unless (eobp)
          (let ((ov (make-overlay (point) (point-max))))
            (overlay-put ov 'face 'shadow)
            (overlay-put ov 'priority 100)
            (push ov my/review-overlays)))))))

(defun my/magit-review-file ()
  "Open the file at point with sugar mode; dim lines outside changed hunks."
  (interactive)
  (let* ((ranges (my/magit-hunk-line-ranges))
         (file   (magit-file-at-point t))
         (path   (and file (expand-file-name file (magit-toplevel)))))
    (unless path (user-error "No file at point"))
    (pop-to-buffer (find-file-noselect path))
    (when ranges
      (my/review-dim-unchanged ranges)
      (goto-char (point-min))
      (forward-line (1- (caar ranges)))
      (recenter 10))))

(after! magit
  (map! :map (magit-diff-mode-map magit-status-mode-map)
        :n "V" #'my/magit-review-file))

;;; LSP
(setq lsp-tailwindcss-skip-config-check t
      lsp-tailwindcss-server-path "/opt/homebrew/bin/tailwindcss-language-server")
(with-eval-after-load 'lsp-mode
  (setq lsp-file-watch-threshold 500
        lsp-enable-file-watchers nil
        lsp-restart 'interactive
        lsp-log-io t))

(advice-add 'y-or-n-p :around
            (lambda (orig prompt)
              (if (and (bound-and-true-p evil-mode)
                       (not (eq evil-state 'emacs)))
                  (evil-with-state emacs (funcall orig prompt))
                (funcall orig prompt))))

(defun pedregal--eglot-active-p ()
  "Return non-nil when pedregal-lsp is active in the current buffer."
  (let ((server (pedregal--current-server)))
    (and server
         (fboundp 'jsonrpc-running-p)
         (jsonrpc-running-p server))))

(defun pedregal--project-server ()
  "Return a live pedregal-lsp server for the Pedregal project, if one exists."
  (when (and (boundp 'eglot--servers-by-project)
             (hash-table-p eglot--servers-by-project))
    (catch 'server
      (maphash
       (lambda (project servers)
         (when (and (consp project)
                    (string-prefix-p pedregal-repo-root (cdr project)))
           (dolist (server servers)
             (when (and (fboundp 'jsonrpc-running-p)
                        (jsonrpc-running-p server))
               (throw 'server server)))))
       eglot--servers-by-project)
      nil)))

(defun pedregal--current-server ()
  "Return the current Pedregal Eglot server, with project fallback."
  (or (ignore-errors (eglot-current-server))
      (pedregal--project-server)))

(defun pedregal-find-definition ()
  "Prefer Pedregal graph definitions, then fall back to gopls/lsp-mode."
  (interactive)
  (if (pedregal--eglot-active-p)
      (xref-find-definitions (thing-at-point 'symbol t))
    (lsp-find-definition)))

(defun pedregal-find-references ()
  "Prefer Pedregal graph references, then fall back to gopls/lsp-mode."
  (interactive)
  (if (pedregal--eglot-active-p)
      (xref-find-references (thing-at-point 'symbol t))
    (lsp-find-references)))

(after! lsp-mode
  (set-lookup-handlers! 'go-mode :async t
    :definition #'pedregal-find-definition
    :references #'pedregal-find-references)
  (set-lookup-handlers! 'go-ts-mode :async t
    :definition #'pedregal-find-definition
    :references #'pedregal-find-references))

(after! lsp-ui
  (setq lsp-ui-peek-enable t
        lsp-ui-peek-show-directory t
        lsp-ui-peek-always-show t)
  (define-key lsp-ui-mode-map [remap xref-find-definitions] #'lsp-ui-peek-find-definitions)
  (define-key lsp-ui-mode-map [remap xref-find-references]  #'lsp-ui-peek-find-references))

(add-hook 'go-ts-mode-hook #'lsp!)
(add-hook 'go-ts-mode-hook #'gofmt-before-save)

(after! dumb-jump
  (setq dumb-jump-default-project "/dev/null")
  (remove-hook 'xref-backend-functions #'dumb-jump-xref-activate))

;; Prevent etags fallback — if lsp can't find it, just fail
(after! xref
  (setq xref-backend-functions '(eglot-xref-backend t))
  (setq xref-show-definitions-function #'consult-xref
        xref-show-xrefs-function       #'consult-xref)
  (add-hook 'lsp-mode-hook
            (lambda ()
              (add-hook 'xref-backend-functions #'lsp--xref-backend nil t))))

;;; FFF file search
(use-package! fff-consult
  :load-path "~/.emacs.local/fff-emacs/lisp"
  :commands (fff-find-file
             fff-grep
             fff-grep-symbol-at-point
             fff-diagnostics
             fff-show-log
             fff-stop
             fff-restart)
  :init
  (setq fff-helper-program
        (expand-file-name "~/.emacs.local/fff-emacs/target/release/fff-emacs-helper"))
  (map! :leader
        :desc "FFF find project file" "p f" #'fff-find-file
        (:prefix ("s" "search")
         :desc "FFF find file" "F" #'fff-find-file
         :desc "FFF grep" "G" #'fff-grep
         :desc "FFF grep symbol" "W" #'fff-grep-symbol-at-point
         :desc "FFF diagnostics" "D" #'fff-diagnostics
         :desc "FFF restart" "R" #'fff-restart)))

;;; Protobuf
(after! lsp-mode
  (add-to-list 'lsp-language-id-configuration '(protobuf-mode . "protobuf"))
  (lsp-register-client
   (make-lsp-client
    :new-connection (lsp-stdio-connection '("/Users/mark/go/bin/bufls" "serve"))
    :activation-fn (lsp-activate-on "protobuf")
    :server-id 'bufls)))
(add-hook 'protobuf-mode-hook #'lsp!)
(add-hook 'protobuf-mode-hook (lambda () (flycheck-mode -1)))

;;; TypeScript / TSX
(when (boundp 'treesit-language-source-alist)
  (add-to-list 'treesit-language-source-alist
               '(typescript "https://github.com/tree-sitter/tree-sitter-typescript" "master" "typescript/src"))
  (add-to-list 'treesit-language-source-alist
               '(tsx "https://github.com/tree-sitter/tree-sitter-typescript" "master" "tsx/src")))
(add-to-list 'auto-mode-alist '("\\.ts\\'" . typescript-ts-mode))
(add-to-list 'auto-mode-alist '("\\.tsx\\'" . tsx-ts-mode))

;;; Go / gopls
(add-to-list 'major-mode-remap-alist '(go-mode . go-ts-mode))
(setenv "GOMEMLIMIT" "16GiB")
(add-hook 'go-ts-mode-hook (lambda () (setq tab-width 2)))
(add-hook 'go-ts-mode-hook
          (lambda ()
            (hs-minor-mode 1)
            (save-excursion
              (goto-char (point-min))
              (when (re-search-forward "^import\\s-*(" nil t)
                (hs-hide-block)))))

;; Pedregal Bazel config lives in .dir-locals.el at repo root
(setq safe-local-variable-values
      '((lsp-go-env (GOPACKAGESDRIVER . "/Users/mark/code/pedregal/scripts/gopackagesdriver.sh")
                    (GO111MODULE . "on"))
        (lsp-go-directory-filters . ["-bazel-bin" "-bazel-out" "-bazel-testlogs" "-bazel-pedregal"])))

;; Pedregal graph/navigation LSP. It auto-starts inside the Pedregal checkout
;; and coexists with gopls/bufls/other language servers while answering
;; Pedregal-domain navigation first.
(defvar pedregal-repo-root "/Users/mark/code/pedregal"
  "Root directory of the Pedregal repository.")

(defvar pedregal-lsp-binary
  "/Users/mark/code/pedregal-studio/app/src-tauri/target/debug/pedregal-lsp"
  "Path to the pedregal-lsp binary.")

(defvar pedregal-eglot-modes
  '(go-mode go-ts-mode protobuf-mode proto-mode yaml-mode bazel-mode
    bazel-build-mode bzl-mode markdown-mode gfm-mode text-mode fundamental-mode)
  "Major modes where pedregal-lsp can be started.")

(defun pedregal-buffer-p ()
  "Return non-nil when the current buffer is a file in Pedregal."
  (and buffer-file-name
       (file-in-directory-p buffer-file-name pedregal-repo-root)))

(defvar-local pedregal-lsp-status nil
  "Buffer-local Pedregal LSP status for the mode line.")

(defvar pedregal-lsp-progress nil
  "Latest Pedregal LSP indexing progress percentage.")

(defvar pedregal-lsp-status-timer nil
  "Timer used to poll pedregal-lsp index status while indexing.")

(defvar pedregal-sombrero-icon "/Users/mark/code/pedregal-studio/assets/sombrero.svg"
  "Sombrero SVG used in the Pedregal mode-line indicator.")
(setq pedregal-sombrero-icon "/Users/mark/code/pedregal-studio/assets/sombrero.svg")

(defun pedregal--face-foreground (&rest faces)
  "Return the first concrete foreground color from FACES."
  (or (seq-some (lambda (face)
                  (let ((foreground (face-foreground face nil t)))
                    (and (stringp foreground) foreground)))
                faces)
      "black"))

(defun pedregal--sombrero-icon ()
  "Return the Pedregal sombrero mode-line image, or an emoji fallback."
  (if (and (display-graphic-p)
           (image-type-available-p 'svg)
           (file-readable-p pedregal-sombrero-icon))
      (let* ((foreground (pedregal--face-foreground
                          'mode-line 'mode-line-active 'default))
             (svg (with-temp-buffer
                    (insert-file-contents pedregal-sombrero-icon)
                    (buffer-string)))
             (svg (replace-regexp-in-string
                   "fill=\"\\(currentColor\\|#[0-9A-Fa-f]+\\)\""
                   (format "fill=\"%s\"" foreground)
                   svg t t)))
        (propertize
         " "
         'display
         (create-image svg 'svg t
                       :height (max 14 (frame-char-height))
                       :ascent 'center)))
    "🤠"))

(defun pedregal--mode-line-status ()
  "Return Pedregal mode-line text for the current buffer."
  (when (and (pedregal-buffer-p) pedregal-lsp-status)
    (let ((icon (pedregal--sombrero-icon)))
      (cond
       ((string= pedregal-lsp-status "ready")
        (format " %s" icon))
       ((string= pedregal-lsp-status "starting")
        (format " %s:…" icon))
       ((string= pedregal-lsp-status "indexing")
        (format " %s:idx" icon))
       (t
        (format " %s:%s" icon pedregal-lsp-status))))))

(unless (member '(:eval (pedregal--mode-line-status)) global-mode-string)
  (setq global-mode-string
        (append global-mode-string '((:eval (pedregal--mode-line-status))))))

(defun pedregal--set-status (status)
  "Set Pedregal mode-line STATUS for the current buffer."
  (setq pedregal-lsp-status status)
  (force-mode-line-update))

(defun pedregal--set-status-all (status)
  "Set Pedregal mode-line STATUS in all live Pedregal buffers."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (pedregal-buffer-p)
        (pedregal--set-status status)))))

(defun pedregal--progress-status (value)
  "Return a Pedregal mode-line status string from LSP progress VALUE."
  (let ((kind (plist-get value :kind))
        (percentage (plist-get value :percentage)))
    (cond
     ((string= kind "end")
      (setq pedregal-lsp-progress nil)
      "ready")
     ((numberp percentage)
      (setq pedregal-lsp-progress percentage)
      (format "indexing %d%%" percentage))
     (pedregal-lsp-progress
      (format "indexing %d%%" pedregal-lsp-progress))
     (t
      "indexing"))))

(defun pedregal--handle-progress-notification (_server method &rest params)
  "Update the Pedregal mode line from Eglot progress notifications."
  (when (string= method "$/progress")
    (let* ((payload (car params))
           (token (plist-get payload :token))
           (value (plist-get payload :value)))
      (when (and (stringp token)
                 (string-prefix-p "pedregal-index-" token)
                 (listp value))
        (pedregal--set-status-all (pedregal--progress-status value))))))

(with-eval-after-load 'eglot
  (unless (advice-member-p #'pedregal--handle-progress-notification
                           'eglot-handle-notification)
    (advice-add 'eglot-handle-notification
                :before #'pedregal--handle-progress-notification)))

(defun pedregal--status-from-index-status (status)
  "Return mode-line text from pedregal-lsp index STATUS."
  (let ((ready (plist-get status :ready))
        (indexing (plist-get status :indexing))
        (percentage (plist-get status :percentage)))
    (cond
     ((and ready (not (eq ready :json-false)))
      (setq pedregal-lsp-progress nil)
      "ready")
     ((numberp percentage)
      (setq pedregal-lsp-progress percentage)
      (format "indexing %d%%" percentage))
     ((and indexing (not (eq indexing :json-false)))
      "indexing")
     (t
      "starting"))))

(defun pedregal--poll-index-status ()
  "Poll pedregal-lsp index status and update all Pedregal mode lines."
  (let ((server (ignore-errors (pedregal--current-server))))
    (if (not server)
        (pedregal--set-status-all "starting")
      (jsonrpc-async-request
       server
       :workspace/executeCommand
       `(:command "pedregal.indexStatus" :arguments [])
       :success-fn
       (lambda (status)
         (let ((mode-line-status (pedregal--status-from-index-status status)))
           (pedregal--set-status-all mode-line-status)
           (when (string= mode-line-status "ready")
             (when (timerp pedregal-lsp-status-timer)
               (cancel-timer pedregal-lsp-status-timer)
               (setq pedregal-lsp-status-timer nil)))))
       :error-fn
       (lambda (_error)
         (pedregal--set-status-all "indexing"))))))

(defun pedregal--ensure-status-poller ()
  "Start polling pedregal-lsp index status."
  (unless (timerp pedregal-lsp-status-timer)
    (setq pedregal-lsp-status-timer
          (run-at-time 0 0.5 #'pedregal--poll-index-status))))

(defun pedregal--start-eglot (&optional quiet)
  "Start pedregal-lsp for the current Pedregal buffer.
When QUIET is non-nil, skip user-facing startup errors."
  (unless (pedregal-buffer-p)
    (unless quiet
      (user-error "This is not a file under %s" pedregal-repo-root)))
  (when (pedregal-buffer-p)
    (if (not (file-executable-p pedregal-lsp-binary))
        (unless quiet
          (user-error "pedregal-lsp is not executable: %s" pedregal-lsp-binary))
      (require 'eglot)
      (pedregal--set-status (if (pedregal--eglot-active-p) "indexing" "starting"))
      (pedregal--ensure-status-poller)
      (unless (pedregal--eglot-active-p)
        (unless quiet
          (message "Starting Pedregal LSP for %s" (file-relative-name buffer-file-name pedregal-repo-root)))
        (let ((modes (delete-dups (cons major-mode (copy-sequence pedregal-eglot-modes)))))
          (setq-local eglot-server-programs
                      `((,modes . (,pedregal-lsp-binary))))
          (pedregal--set-status "indexing")
          (eglot-ensure)
          (unless (ignore-errors (eglot-current-server))
            (eglot modes (project-current) 'eglot-lsp-server (list pedregal-lsp-binary) nil))))
      ;; Make Pedregal/Eglot the first xref backend in this buffer. Keep lsp-mode
      ;; backends such as gopls as fallbacks where they are active.
      (add-hook 'xref-backend-functions #'eglot-xref-backend nil t)
      (when (fboundp 'lsp--xref-backend)
        (add-hook 'xref-backend-functions #'lsp--xref-backend t t)))))

(defun pedregal-eglot ()
  "Start pedregal-lsp for the current Pedregal buffer."
  (interactive)
  (pedregal--start-eglot nil))

(defun pedregal-reindex ()
  "Ask pedregal-lsp to reindex the workspace."
  (interactive)
  (unless (pedregal--eglot-active-p)
    (pedregal--start-eglot nil))
  (pedregal--set-status "indexing")
  (pedregal--ensure-status-poller)
  (eglot-execute-command (eglot-current-server) "pedregal.reindex" [])
  (pedregal--poll-index-status))

(defun pedregal--file-path-from-uri (uri)
  "Return a local file path for file URI."
  (require 'url-util)
  (url-unhex-string (string-remove-prefix "file://" uri)))

(defun pedregal--graph-candidate-label (graph)
  "Return completion label for GRAPH."
  (let* ((name (plist-get graph :name))
         (detail (plist-get graph :detail))
         (uri (plist-get graph :uri))
         (line (1+ (or (plist-get graph :line) 0)))
         (path (and uri (pedregal--file-path-from-uri uri)))
         (relative (and path (file-relative-name path pedregal-repo-root))))
    (format "%s  %s:%d%s"
            name
            (or relative "?")
            line
            (if (and detail (not (string-empty-p detail)))
                (format "  %s" detail)
              ""))))

(defun pedregal--command-buffer ()
  "Return a buffer suitable for Pedregal LSP commands."
  (if (and (pedregal-buffer-p)
           (not (memq major-mode '(gfm-mode markdown-mode))))
      (current-buffer)
    (find-file-noselect
     (let ((anchor (expand-file-name "nodes/platform/dre/dre.go" pedregal-repo-root)))
       (if (file-readable-p anchor)
           anchor
         (expand-file-name "README.md" pedregal-repo-root))))))

(defun pedregal--current-server-wait ()
  "Return the current Eglot server, waiting briefly for startup."
  (let ((deadline (+ (float-time) 10))
        server)
    (while (and (not server) (< (float-time) deadline))
      (setq server (pedregal--current-server))
      (unless server
        (sit-for 0.2)))
    server))

(defun pedregal--list-graphs ()
  "Return graph definitions from pedregal-lsp."
  (let ((server (pedregal--current-server-wait)))
    (unless server
      (user-error "Pedregal LSP did not start"))
    (append
     (eglot--request
      server
      :workspace/executeCommand
      `(:command "pedregal.listGraphs" :arguments []))
     nil)))

(defun pedregal--list-graphs-wait ()
  "Return graph definitions, waiting briefly while the first index completes."
  (let ((deadline (+ (float-time) 90))
        graphs)
    (while (and (not graphs) (< (float-time) deadline))
      (setq graphs (pedregal--list-graphs))
      (unless graphs
        (sleep-for 0.5)))
    graphs))

(defun pedregal--start-selected-graph (graph)
  "Start GRAPH through pedregal-lsp."
  (let* ((server (pedregal--current-server-wait))
         (result (eglot--request
                  server
                  :workspace/executeCommand
                  `(:command "pedregal.startGraph" :arguments [,graph])))
         (ok (plist-get result :ok)))
    (if (and ok (not (eq ok :json-false)))
        (message "Pedregal graph %s started at %s; logs: %s"
                 (plist-get result :graph_id)
                 (plist-get result :server_address)
                 (plist-get result :log_path))
      (user-error "Failed to start Pedregal graph: %s"
                  (or (plist-get result :error) "unknown error")))))

(defun pedregal--graph-dependencies (graph)
  "Return runtime dependencies for GRAPH from pedregal-lsp."
  (let ((server (pedregal--current-server-wait)))
    (unless server
      (user-error "Pedregal LSP did not start"))
    (let* ((result (eglot--request
                    server
                    :workspace/executeCommand
                    `(:command "pedregal.graphDependencies" :arguments [,graph])))
           (ok (plist-get result :ok)))
      (unless (and ok (not (eq ok :json-false)))
        (user-error "Failed to discover graph dependencies: %s"
                    (or (plist-get result :error) "unknown error")))
      (append (or (plist-get result :dependencies) []) nil))))

(defvar pedregal-graph-start-config-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c C-c") #'pedregal-graph-start-config-submit)
    (define-key map (kbd "C-c C-k") #'kill-current-buffer)
    map)
  "Keymap for Pedregal graph start config buffers.")

(defvar-local pedregal-start-config-graph nil
  "Graph plist associated with a Pedregal graph start config buffer.")

(define-derived-mode pedregal-graph-start-config-mode text-mode "Pedregal-Start"
  "Mode for editing Pedregal graph start environment."
  (setq-local comment-start "# "))

(defun pedregal--graph-with-env (graph env)
  "Return GRAPH plist with ENV hash-table attached."
  (let ((copy (copy-sequence graph)))
    (setq copy (plist-put copy :env env))
    copy))

(defun pedregal--parse-start-env-buffer ()
  "Parse KEY=VALUE lines from the current start config buffer."
  (let ((env (make-hash-table :test 'equal)))
    (save-excursion
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (string-trim (buffer-substring-no-properties
                                  (line-beginning-position)
                                  (line-end-position)))))
          (when (and (not (string-empty-p line))
                     (not (string-prefix-p "#" line))
                     (string-match "\\`\\([^=[:space:]]+\\)=\\(.*\\)\\'" line))
            (puthash (match-string 1 line) (match-string 2 line) env)))
        (forward-line 1)))
    env))

(defun pedregal-graph-start-config-submit ()
  "Start the graph described by the current Pedregal start config buffer."
  (interactive)
  (let ((graph pedregal-start-config-graph)
        (env (pedregal--parse-start-env-buffer)))
    (unless graph
      (user-error "No graph is associated with this buffer"))
    (pedregal--start-selected-graph (pedregal--graph-with-env graph env))))

(defun pedregal--configure-and-start-selected-graph (graph)
  "Open an editable start configuration for GRAPH."
  (let* ((deps (pedregal--graph-dependencies graph))
         (name (or (plist-get graph :name) "graph"))
         (buffer (get-buffer-create (format "*Pedregal Start %s*" name))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "# Graph: %s\n" name))
        (insert "# Edit KEY=VALUE lines, then press C-c C-c to start. C-c C-k cancels.\n\n")
        (dolist (dep deps)
          (let ((kind (plist-get dep :kind))
                (dep-name (plist-get dep :name))
                (provider (plist-get dep :provider))
                (local-default (plist-get dep :local_default))
                (source (plist-get dep :source_file))
                (line (plist-get dep :line)))
            (cond
             ((string= kind "env")
              (insert (format "# %s provider at %s:%s\n" provider source line))
              (insert (format "%s=%s\n\n"
                              dep-name
                              (or (getenv dep-name) local-default ""))))
             ((string= kind "vault")
              (insert (format "# vault %s required by %s at %s:%s\n"
                              dep-name provider source line)))))))
      (setq-local pedregal-start-config-graph graph)
      (pedregal-graph-start-config-mode))
    (pop-to-buffer buffer)))

(defvar-local pedregal-graph-button-overlays nil
  "Inline graph start button overlays in the current buffer.")

(defvar-local pedregal-graph-button-refresh-timer nil
  "Pending Pedregal graph button refresh timer for the current buffer.")

(defconst pedregal-spinner-frames
  ["⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏"]
  "Braille spinner frames for Pedregal async actions.")

(defun pedregal-clear-graph-buttons ()
  "Remove inline Pedregal graph buttons from the current buffer."
  (mapc #'delete-overlay pedregal-graph-button-overlays)
  (setq pedregal-graph-button-overlays nil))

(defun pedregal--graph-at-line (graphs path line)
  "Return graph from GRAPHS at PATH and zero-based LINE."
  (seq-find
   (lambda (graph)
     (let ((uri (plist-get graph :uri)))
       (and uri
            (string= (file-truename (pedregal--file-path-from-uri uri))
                     (file-truename path))
            (= (or (plist-get graph :line) -1) line))))
   graphs))

(defun pedregal--graph-by-name (graphs name)
  "Return graph named NAME from GRAPHS."
  (seq-find (lambda (graph)
              (string= (plist-get graph :name) name))
            graphs))

(defun pedregal--graph-in-file-p (graph path)
  "Return non-nil if GRAPH is located in PATH."
  (let ((uri (plist-get graph :uri)))
    (and uri
         (string= (file-truename (pedregal--file-path-from-uri uri))
                  (file-truename path)))))

(defun pedregal--render-graph-button (graph)
  "Render an inline start button for GRAPH at its LSP location."
  (let* ((line (or (plist-get graph :line) 0))
         (name (or (plist-get graph :name) "graph")))
    (save-excursion
      (goto-char (point-min))
      (forward-line line)
      (let* ((start (line-beginning-position))
             (anchor (if (bobp) start (1- start)))
             (label (format " ▶ Start %s " name))
             (ov (make-overlay anchor
                               (min (point-max) (1+ anchor))
                               nil
                               t
                               nil))
             (text (propertize label
                               'face '(:inherit link :weight bold)
                               'mouse-face 'highlight
                               'help-echo "Start this Pedregal graph locally"))
             (button (make-text-button
                      text nil
                      'action #'pedregal--button-start-graph
                      'follow-link t
                      'pedregal-graph graph
                      'pedregal-overlay ov)))
        (overlay-put ov 'after-string (concat button "\n"))
        (push ov pedregal-graph-button-overlays)
        ov))))

(defun pedregal--button-start-graph (button)
  "Start the graph stored on BUTTON."
  (let ((graph (button-get button 'pedregal-graph))
        (overlay (button-get button 'pedregal-overlay)))
    (unless graph
      (user-error "No Pedregal graph stored on this button"))
    (pedregal--start-selected-graph-async graph overlay)))

(defun pedregal--set-graph-button-state (overlay text &optional action graph)
  "Set OVERLAY graph button TEXT, optionally clickable with ACTION for GRAPH."
  (when (and overlay (overlayp overlay) (overlay-buffer overlay))
    (let ((rendered
           (if action
               (make-text-button
                text nil
                'action action
                'follow-link t
                'pedregal-graph graph
                'pedregal-overlay overlay)
             (propertize text 'face '(:inherit font-lock-comment-face)))))
      (overlay-put overlay 'after-string (concat rendered "\n"))
      (force-window-update (overlay-buffer overlay))
      (redisplay t))))

(defun pedregal--start-selected-graph-async (graph overlay)
  "Start GRAPH through pedregal-lsp asynchronously and update OVERLAY."
  (let* ((server (pedregal--current-server-wait))
         (name (or (plist-get graph :name) "graph"))
         (frame 0)
         timer)
    (setq timer
          (run-at-time
           0 0.12
           (lambda ()
             (setq frame (mod (1+ frame) (length pedregal-spinner-frames)))
             (pedregal--set-graph-button-state
              overlay
              (format " %s Starting %s "
                      (aref pedregal-spinner-frames frame)
                      name)))))
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.startGraph" :arguments [,graph])
     :success-fn
     (lambda (result)
       (when (timerp timer)
         (cancel-timer timer))
       (let ((ok (plist-get result :ok)))
         (if (and ok (not (eq ok :json-false)))
             (let ((running-graph (append result
                                          (list :pedregal_overlay overlay
                                                :pedregal_source_graph graph))))
               (pedregal--set-graph-button-state
                overlay
                (format " ✓ Running %s  [controls] " (plist-get result :graph_id))
                (lambda (_button)
                  (pedregal--show-graph-controls running-graph))
                running-graph)
               (message "Pedregal graph %s started at %s; logs: %s"
                        (plist-get result :graph_id)
                        (plist-get result :server_address)
                        (plist-get result :log_path))
               (pedregal--show-graph-controls running-graph))
           (pedregal--set-graph-button-state
            overlay
            (format " ✗ Failed to start %s " name)
            #'pedregal--button-start-graph
            graph)
           (message "Failed to start Pedregal graph: %s"
                    (or (plist-get result :error) "unknown error")))))
     :error-fn
     (lambda (error)
       (when (timerp timer)
         (cancel-timer timer))
       (pedregal--set-graph-button-state
        overlay
        (format " ✗ Failed to start %s " name)
        #'pedregal--button-start-graph
        graph)
       (message "Failed to start Pedregal graph: %s" error))
     :timeout-fn
     (lambda ()
       (when (timerp timer)
         (cancel-timer timer))
       (pedregal--set-graph-button-state
        overlay
        (format " ✗ Timed out starting %s " name)
        #'pedregal--button-start-graph
        graph)
       (message "Timed out starting Pedregal graph %s" name))
     :timeout 600)))

(defun pedregal-refresh-graph-buttons ()
  "Render inline start buttons for Pedregal graph definitions in this buffer."
  (interactive)
  (pedregal-clear-graph-buttons)
  (cond
   ((not (pedregal-buffer-p))
    (when (called-interactively-p 'interactive)
      (message "Pedregal graph buttons only appear inside %s" pedregal-repo-root)))
   ((not buffer-file-name)
    (when (called-interactively-p 'interactive)
      (message "Pedregal graph buttons need a file-backed buffer")))
   ((not (memq major-mode '(go-mode go-ts-mode)))
    (when (called-interactively-p 'interactive)
      (message "Pedregal graph buttons currently render in Go graph registration files")))
   (t
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot t))
    (let ((graphs (ignore-errors (pedregal--list-graphs)))
          (found 0))
      (if (not graphs)
          (progn
            (pedregal-graph-buttons-ensure 3)
            (when (called-interactively-p 'interactive)
              (message "Pedregal graph index is not ready yet; retrying button refresh")))
        (dolist (graph graphs)
          (when (pedregal--graph-in-file-p graph buffer-file-name)
            (pedregal--render-graph-button graph)
            (setq found (1+ found))))
        (when (called-interactively-p 'interactive)
          (message "Pedregal graph buttons: %d in %s"
                   found
                   (file-name-nondirectory buffer-file-name))))))))

(defun pedregal-graph-buttons-ensure (&optional delay)
  "Refresh Pedregal graph buttons after the buffer settles."
  (when (and (pedregal-buffer-p)
             (memq major-mode '(go-mode go-ts-mode)))
    (when (timerp pedregal-graph-button-refresh-timer)
      (cancel-timer pedregal-graph-button-refresh-timer))
    (setq pedregal-graph-button-refresh-timer
          (run-at-time (or delay 1) nil
                       (lambda (buffer)
                         (when (buffer-live-p buffer)
                           (with-current-buffer buffer
                             (setq pedregal-graph-button-refresh-timer nil)
                             (pedregal-refresh-graph-buttons))))
                       (current-buffer)))))

(defun pedregal--running-graphs ()
  "Return running Pedregal graphs from pedregal-lsp."
  (let ((server (pedregal--current-server-wait)))
    (unless server
      (user-error "Pedregal LSP did not start"))
    (append
     (eglot--request
      server
      :workspace/executeCommand
      `(:command "pedregal.listRunningGraphs" :arguments []))
     nil)))

(defun pedregal--true-p (value)
  "Return non-nil when VALUE is a true JSON/Lisp boolean."
  (and value (not (eq value :json-false))))

(defun pedregal--running-tunnels ()
  "Return running Pedregal devbox tunnels from pedregal-lsp."
  (let ((server (pedregal--current-server-wait)))
    (append
     (eglot--request
      server
      :workspace/executeCommand
      `(:command "pedregal.listTunnels" :arguments []))
     nil)))

(defun pedregal--running-graph-label (graph)
  "Return completion label for running GRAPH."
  (format "%s  %s  %s  %s"
          (plist-get graph :graph_id)
          (or (plist-get graph :server_address) "?")
          (or (plist-get graph :status) "?")
          (or (plist-get graph :bazel_target) "")))

(defun pedregal--graph-id (graph)
  "Return the best available user-facing graph id for GRAPH."
  (or (plist-get graph :graph_id)
      (plist-get graph :name)
      (plist-get graph :label)
      "?"))

(defun pedregal--graph-services-label (graph)
  "Return a compact service summary for GRAPH."
  (let ((services (plist-get graph :services)))
    (if services
        (mapconcat #'identity
                   (seq-filter (lambda (service)
                                 (not (string-prefix-p "grpc." service)))
                               services)
                   ", ")
      "")))

(defun pedregal--choose-running-graph ()
  "Pick a running Pedregal graph."
  (let* ((graphs (pedregal--running-graphs))
         (candidates (mapcar (lambda (graph)
                               (cons (pedregal--running-graph-label graph) graph))
                             graphs)))
    (unless candidates
      (user-error "No Pedregal graphs are running in this LSP session"))
    (cdr (assoc (completing-read "Running Pedregal graph: " candidates nil t)
                candidates))))

(defvar-local pedregal-dashboard-graphs nil
  "Last graph list rendered in the Pedregal dashboard.")

(defvar-local pedregal-dashboard-tunnels nil
  "Last tunnel list rendered in the Pedregal dashboard.")

(defvar-local pedregal-dashboard-loading-graphs nil
  "Non-nil while the Pedregal dashboard is loading graphs.")

(defvar-local pedregal-dashboard-loading-tunnels nil
  "Non-nil while the Pedregal dashboard is loading tunnels.")

(defvar-local pedregal-dashboard-server nil
  "Eglot server used by the Pedregal dashboard buffer.")

(defconst pedregal-dashboard-buffer-name "*Pedregal Graphs*"
  "Buffer name for the Pedregal graph dashboard.")

(defun pedregal--dashboard-current-graph ()
  "Return the Pedregal graph stored on the current dashboard line."
  (or (get-text-property (point) 'pedregal-graph)
      (save-excursion
        (beginning-of-line)
        (get-text-property (point) 'pedregal-graph))))

(defun pedregal--dashboard-refresh ()
  "Refresh the running Pedregal graph dashboard."
  (interactive)
  (pedregal--dashboard-refresh-async))

(defun pedregal--dashboard-repaint ()
  "Repaint the Pedregal dashboard from local async state."
  (pedregal--render-running-graphs-dashboard
   pedregal-dashboard-graphs
   pedregal-dashboard-tunnels
   pedregal-dashboard-loading-graphs
   pedregal-dashboard-loading-tunnels))

(defun pedregal--dashboard-refresh-async ()
  "Refresh the Pedregal dashboard without blocking Emacs."
  (let ((server (or pedregal-dashboard-server
                    (pedregal--current-server-wait))))
    (setq-local pedregal-dashboard-server server)
    (setq-local pedregal-dashboard-graphs nil)
    (setq-local pedregal-dashboard-tunnels nil)
    (setq-local pedregal-dashboard-loading-graphs t)
    (setq-local pedregal-dashboard-loading-tunnels t)
    (pedregal--dashboard-repaint)
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.listTunnels" :arguments [])
     :success-fn
     (lambda (result)
       (when-let ((dashboard (get-buffer pedregal-dashboard-buffer-name)))
         (with-current-buffer dashboard
           (setq-local pedregal-dashboard-tunnels (append result nil))
           (setq-local pedregal-dashboard-loading-tunnels nil)
           (pedregal--dashboard-repaint))))
     :error-fn
     (lambda (error)
       (when-let ((dashboard (get-buffer pedregal-dashboard-buffer-name)))
         (with-current-buffer dashboard
           (setq-local pedregal-dashboard-tunnels nil)
           (setq-local pedregal-dashboard-loading-tunnels nil)
           (message "Failed to list Pedregal tunnels: %s" error)
           (pedregal--dashboard-repaint))))
     :timeout 30)
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.listRunningGraphs" :arguments [])
     :success-fn
     (lambda (result)
       (when-let ((dashboard (get-buffer pedregal-dashboard-buffer-name)))
         (with-current-buffer dashboard
           (setq-local pedregal-dashboard-graphs (append result nil))
           (setq-local pedregal-dashboard-loading-graphs nil)
           (pedregal--dashboard-repaint))))
     :error-fn
     (lambda (error)
       (when-let ((dashboard (get-buffer pedregal-dashboard-buffer-name)))
         (with-current-buffer dashboard
           (setq-local pedregal-dashboard-graphs nil)
           (setq-local pedregal-dashboard-loading-graphs nil)
           (message "Failed to list Pedregal graphs: %s" error)
           (pedregal--dashboard-repaint))))
     :timeout 60)))

(defun pedregal--start-tunnel (cell)
  "Start a managed devbox tunnel for CELL."
  (let ((server (or pedregal-dashboard-server
                    (pedregal--current-server-wait))))
    (message "Starting devbox tunnel %s..." cell)
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.startTunnel" :arguments [(:cell ,cell)])
     :success-fn
     (lambda (result)
       (if (pedregal--true-p (plist-get result :ok))
           (progn
             (message "Devbox tunnel %s ready at %s"
                      (plist-get result :cell)
                      (or (plist-get result :address) "127.0.0.1:16001"))
             (when (get-buffer pedregal-dashboard-buffer-name)
               (with-current-buffer pedregal-dashboard-buffer-name
                 (pedregal--dashboard-refresh))))
         (message "Failed to start devbox tunnel: %s"
                  (or (plist-get result :error) "unknown error"))))
     :error-fn (lambda (error) (message "Failed to start devbox tunnel: %s" error))
     :timeout-fn (lambda () (message "Timed out starting devbox tunnel %s" cell))
     :timeout 120)))

(defun pedregal--stop-tunnel (tunnel)
  "Stop managed devbox TUNNEL."
  (let* ((cell (or (plist-get tunnel :cell) "usw2"))
         (result (ignore-errors
                   (eglot--request
                    (pedregal--current-server-wait)
                    :workspace/executeCommand
                   `(:command "pedregal.stopTunnel"
                      :arguments [(:cell ,cell)])))))
    (if (pedregal--true-p (plist-get result :ok))
        (message "Stopped devbox tunnel %s" cell)
      (user-error "Failed to stop devbox tunnel %s: %s"
                  cell
                  (or (plist-get result :error) "unknown error")))))

(defun pedregal--dashboard-call ()
  "Call the graph at point in the Pedregal dashboard."
  (interactive)
  (let ((graph (pedregal--dashboard-current-graph)))
    (unless graph
      (user-error "No Pedregal graph on this line"))
    (pedregal--open-graph-request-buffer graph)))

(defun pedregal--dashboard-kill ()
  "Kill the graph at point in the Pedregal dashboard without prompting."
  (interactive)
  (let ((graph (pedregal--dashboard-current-graph)))
    (unless graph
      (user-error "No Pedregal graph on this line"))
    (pedregal--stop-graph graph)
    (pedregal--dashboard-refresh)))

(defun pedregal--insert-dashboard-graph (graph)
  "Insert one GRAPH row in the running graph dashboard."
  (let* ((start (point))
         (graph-id (pedregal--graph-id graph))
         (managed (pedregal--true-p (plist-get graph :managed)))
         (inferred (pedregal--true-p (plist-get graph :inferred)))
         (status (or (plist-get graph :status) "?"))
         (address (or (plist-get graph :server_address) "?"))
         (target (or (plist-get graph :bazel_target) ""))
         (ttl (plist-get graph :ttl_seconds))
         (services (pedregal--graph-services-label graph)))
    (insert (propertize graph-id 'face 'font-lock-function-name-face)
            "\n")
    (insert "  " (propertize status 'face (if managed 'success 'warning))
            "  " address
            (cond
             (managed "  managed")
             (inferred "  inferred from service")
             (t "  guessed from port"))
            "\n")
    (when (not (string-empty-p target))
      (insert "  " target "\n"))
    (when (and managed (numberp ttl))
      (insert "  stops in: " (format-seconds "%h hours %m minutes" ttl) "\n"))
    (when (not (string-empty-p services))
      (insert "  services: " services "\n"))
    (insert "  ")
    (insert-text-button
     "[ Call ]"
     'action (lambda (_button) (pedregal--open-graph-request-buffer graph))
     'follow-link t
     'help-echo "Open a request JSON buffer for this graph")
    (insert "  ")
    (insert-text-button
     "[ Kill ]"
     'action (lambda (_button)
               (pedregal--stop-graph graph)
               (pedregal--dashboard-refresh))
     'follow-link t
     'help-echo "Stop this graph without asking")
    (insert "\n\n")
    (add-text-properties start (point) `(pedregal-graph ,graph))))

(defun pedregal--insert-dashboard-tunnel (tunnel)
  "Insert one TUNNEL row in the Pedregal dashboard."
  (let* ((cell (or (plist-get tunnel :cell) "?"))
         (managed (pedregal--true-p (plist-get tunnel :managed)))
         (status (or (plist-get tunnel :status) "?"))
         (address (or (plist-get tunnel :address) "127.0.0.1:16001")))
    (insert (propertize (format "Tunnel %s" cell) 'face 'font-lock-keyword-face) "\n")
    (insert "  " (propertize status 'face (if managed 'success 'warning))
            "  " address
            (if managed "  managed" "  discovered")
            "\n")
    (when managed
      (insert "  ")
      (insert-text-button
       "[ Kill ]"
       'action (lambda (_button)
                 (pedregal--stop-tunnel tunnel)
                 (pedregal--dashboard-refresh))
       'follow-link t
       'help-echo "Stop this devbox tunnel without asking")
      (insert "\n"))
    (insert "\n")))

(defun pedregal--render-running-graphs-dashboard
    (graphs &optional tunnels loading-graphs loading-tunnels)
  "Render GRAPHS and TUNNELS in the current buffer."
  (setq-local header-line-format " Pedregal   r: refresh   c/RET: call graph   k: kill graph   q: close ")
  (read-only-mode -1)
  (special-mode)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert (propertize "Pedregal\n" 'face '(:height 1.4 :weight bold)))
    (insert "Devbox tunnel uses 127.0.0.1:16001. Graph Runner ports 50051-50060 are scanned.\n\n")
    (insert (propertize "Tunnels\n" 'face '(:weight bold)))
    (cond
     (loading-tunnels
      (insert "Loading tunnels...\n\n"))
     (tunnels
        (dolist (tunnel tunnels)
          (pedregal--insert-dashboard-tunnel tunnel)))
     (t
       (insert "  ")
       (insert-text-button
        "[ Start usw2 ]"
        'action (lambda (_button)
                  (pedregal--start-tunnel "usw2"))
        'follow-link t)
       (insert "  ")
       (insert-text-button
        "[ Start euw1 ]"
        'action (lambda (_button)
                  (pedregal--start-tunnel "euw1"))
        'follow-link t)
       (insert "\n\n")))
    (insert (propertize "Graphs\n" 'face '(:weight bold)))
    (cond
     (loading-graphs
      (insert "Loading running graphs...\n\n"))
     (graphs
      (dolist (graph graphs)
        (pedregal--insert-dashboard-graph graph)))
     (t
       (insert "No running Pedregal graphs found.\n\n")
       (insert-text-button
        "[ Refresh ]"
        'action (lambda (_button) (pedregal--dashboard-refresh))
        'follow-link t)))
    (goto-char (point-min)))
  (local-set-key (kbd "r") #'pedregal--dashboard-refresh)
  (local-set-key (kbd "g") #'pedregal--dashboard-refresh)
  (local-set-key (kbd "c") #'pedregal--dashboard-call)
  (local-set-key (kbd "RET") #'pedregal--dashboard-call)
  (local-set-key (kbd "k") #'pedregal--dashboard-kill)
  (local-set-key (kbd "q") #'quit-window)
  (when (fboundp 'evil-local-set-key)
    (evil-local-set-key 'normal (kbd "r") #'pedregal--dashboard-refresh)
    (evil-local-set-key 'normal (kbd "g r") #'pedregal--dashboard-refresh)
    (evil-local-set-key 'normal (kbd "c") #'pedregal--dashboard-call)
    (evil-local-set-key 'normal (kbd "RET") #'pedregal--dashboard-call)
    (evil-local-set-key 'normal (kbd "k") #'pedregal--dashboard-kill)
    (evil-local-set-key 'normal (kbd "q") #'quit-window))
  (read-only-mode 1))

(defun pedregal-list-running-graphs ()
  "Show running Pedregal graphs in a full-window dashboard."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (let ((server (pedregal--current-server-wait)))
      (with-current-buffer (get-buffer-create pedregal-dashboard-buffer-name)
        (setq-local pedregal-dashboard-server server)
        (setq-local pedregal-dashboard-graphs nil)
        (setq-local pedregal-dashboard-tunnels nil)
        (setq-local pedregal-dashboard-loading-graphs nil)
        (setq-local pedregal-dashboard-loading-tunnels nil)
        (pedregal--render-running-graphs-dashboard nil nil nil nil)
        (switch-to-buffer (current-buffer))
        (delete-other-windows)
        (when server
          (pedregal--dashboard-refresh-async))))))

(defvar-local pedregal-request-graph nil
  "Running graph associated with this Pedregal request buffer.")

(defvar-local pedregal-request-fallback-json nil
  "Fallback JSON used before a generated Pedregal request example is loaded.")

(defun pedregal--ensure-local-keymap ()
  "Ensure the current buffer has a local keymap."
  (unless (current-local-map)
    (use-local-map (make-sparse-keymap))))

(defun pedregal--render-graph-call-result (result)
  "Render Pedregal graph call RESULT."
  (with-current-buffer (get-buffer-create "*Pedregal Graph Call*")
    (read-only-mode -1)
    (pedregal--ensure-local-keymap)
    (erase-buffer)
    (when (plist-get result :diagnostic)
      (insert "Diagnostic:\n" (plist-get result :diagnostic) "\n\n"))
    (when (plist-get result :selected_service)
      (insert "Selected service:\n" (plist-get result :selected_service) "\n\n"))
    (when (plist-get result :available_services)
      (insert "Available services:\n")
      (dolist (service (plist-get result :available_services))
        (insert "- " service "\n"))
      (insert "\n"))
    (insert "Command:\n" (or (plist-get result :command) "") "\n\n")
    (insert "STDOUT:\n" (or (plist-get result :stdout) "") "\n\n")
    (insert "STDERR:\n" (or (plist-get result :stderr) "") "\n")
    (when (plist-get result :log_tail)
      (insert "\nGraph log tail:\n" (plist-get result :log_tail) "\n"))
    (goto-char (point-min))
    (when (fboundp 'evil-local-set-key)
      (evil-local-set-key 'normal (kbd "q") #'quit-window))
    (read-only-mode 1)
    (display-buffer (current-buffer))))

(defun pedregal--execute-graph-call-async (graph json)
  "Call running Pedregal GRAPH with request JSON without blocking Emacs."
  (let ((server (pedregal--current-server-wait))
        (graph-id (pedregal--graph-id graph)))
    (with-current-buffer (get-buffer-create "*Pedregal Graph Call*")
      (read-only-mode -1)
      (pedregal--ensure-local-keymap)
      (erase-buffer)
      (insert (format "Calling %s...\n\n" graph-id))
      (insert "Waiting for grpcurl result.\n")
      (goto-char (point-min))
      (when (fboundp 'evil-local-set-key)
        (evil-local-set-key 'normal (kbd "q") #'quit-window))
      (read-only-mode 1)
      (display-buffer (current-buffer)))
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.callGraph"
       :arguments [(:graph_id ,(plist-get graph :graph_id)
                    :server_address ,(plist-get graph :server_address)
                    :port ,(plist-get graph :port)
                    :request_json ,json)])
     :success-fn
     (lambda (result)
       (pedregal--render-graph-call-result result)
       (unless (and (plist-get result :ok)
                    (not (eq (plist-get result :ok) :json-false)))
         (message "Pedregal graph call failed; see *Pedregal Graph Call*")))
     :error-fn
     (lambda (error)
       (pedregal--render-graph-call-result
        (list :stderr (format "%s" error))))
     :timeout-fn
     (lambda ()
       (pedregal--render-graph-call-result
        (list :stderr (format "Timed out calling %s" graph-id))))
     :timeout 600)))

(defun pedregal-submit-graph-request ()
  "Submit the current request buffer as JSON for its Pedregal graph."
  (interactive)
  (unless pedregal-request-graph
    (user-error "This buffer is not attached to a running Pedregal graph"))
  (let ((json (string-trim
               (buffer-substring-no-properties (point-min) (point-max)))))
    (unless (ignore-errors (json-parse-string json) t)
      (user-error "Request buffer is not valid JSON"))
    (message "Calling Pedregal graph %s..." (pedregal--graph-id pedregal-request-graph))
    (pedregal--execute-graph-call-async pedregal-request-graph json)))

(defun pedregal-load-request-example ()
  "Load an LSP-generated request example into the current request buffer."
  (interactive)
  (unless pedregal-request-graph
    (user-error "This buffer is not attached to a running Pedregal graph"))
  (message "Loading Pedregal request example for %s..." (pedregal--graph-id pedregal-request-graph))
  (pedregal--fill-request-template-async
   (current-buffer)
   pedregal-request-graph
   (or pedregal-request-fallback-json
       (buffer-substring-no-properties (point-min) (point-max)))))

(defun pedregal--request-template (graph)
  "Return starter JSON for GRAPH."
  (or (plist-get graph :request_json)
      (plist-get graph :requestJson)
      "{\n  \n}\n"))

(defun pedregal--fill-request-template-async (buffer graph fallback)
  "Fill BUFFER with an LSP-generated request template for GRAPH."
  (when-let ((server (pedregal--current-server)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq-local header-line-format
                    (format " Pedregal request for %s   loading example...   c: call   e: retry   q: quit "
                            (pedregal--graph-id graph)))))
    (jsonrpc-async-request
     server
     :workspace/executeCommand
     `(:command "pedregal.requestTemplate"
       :arguments [(:graph_id ,(plist-get graph :graph_id))])
     :success-fn
     (lambda (result)
       (when (buffer-live-p buffer)
         (if (and (plist-get result :ok)
                  (not (eq (plist-get result :ok) :json-false))
                  (plist-get result :request_json))
             (with-current-buffer buffer
               (when (string= (string-trim
                               (buffer-substring-no-properties (point-min) (point-max)))
                              (string-trim fallback))
                 (let ((inhibit-read-only t))
                   (erase-buffer)
                   (insert (plist-get result :request_json))
                   (goto-char (point-min))))
               (setq-local header-line-format
                           (format " Pedregal request for %s   c: call   e: example   q: quit "
                                   (pedregal--graph-id graph)))
               (message "Loaded Pedregal request example for %s/%s"
                        (or (plist-get result :service) "?")
                        (or (plist-get result :method) "?")))
           (message "Pedregal request example unavailable: %s"
                    (or (plist-get result :error) "unknown error"))
           (with-current-buffer buffer
             (setq-local header-line-format
                         (format " Pedregal request for %s   example unavailable   c: call   e: retry   q: quit "
                                 (pedregal--graph-id graph)))))))
     :error-fn
     (lambda (_error)
       (when (buffer-live-p buffer)
         (with-current-buffer buffer
           (setq-local header-line-format
                       (format " Pedregal request for %s   example unavailable   c: call   e: retry   q: quit "
                               (pedregal--graph-id graph))))
         (message "Pedregal request example unavailable; using editable fallback JSON")))
     :timeout-fn
     (lambda ()
       (when (buffer-live-p buffer)
         (with-current-buffer buffer
           (setq-local header-line-format
                       (format " Pedregal request for %s   example timed out   c: call   e: retry   q: quit "
                               (pedregal--graph-id graph))))
         (message "Timed out loading Pedregal request example; press e to retry")))
     :timeout 20)))

(defun pedregal--open-graph-request-buffer (graph)
  "Open an editable request JSON buffer for running Pedregal GRAPH."
  (let* ((graph-id (pedregal--graph-id graph))
         (buffer (get-buffer-create (format "*Pedregal Request: %s*" graph-id)))
         (fallback (pedregal--request-template graph)))
    (with-current-buffer buffer
      (read-only-mode -1)
      (cond
       ((fboundp 'js-json-mode) (js-json-mode))
       ((fboundp 'json-mode) (json-mode))
       (t (fundamental-mode)))
      (erase-buffer)
      (insert fallback)
      (goto-char (point-min))
      (setq-local pedregal-request-graph graph)
      (setq-local pedregal-request-fallback-json fallback)
      (setq-local header-line-format
                  (format " Pedregal request for %s   c: call   e: example   q: quit "
                          graph-id))
      (pedregal--ensure-local-keymap)
      (local-set-key (kbd "C-c C-c") #'pedregal-submit-graph-request)
      (local-set-key (kbd "C-c C-e") #'pedregal-load-request-example)
      (when (fboundp 'evil-local-set-key)
        (evil-local-set-key 'normal (kbd "c") #'pedregal-submit-graph-request)
        (evil-local-set-key 'normal (kbd "e") #'pedregal-load-request-example)
        (evil-local-set-key 'normal (kbd "q") #'quit-window))
      (message "Edit JSON for %s, then press C-c C-c to call it; C-c C-e loads an example" graph-id))
    (pop-to-buffer buffer)
    (pedregal-load-request-example)))

(defun pedregal--stop-graph (graph)
  "Stop running Pedregal GRAPH."
  (let* ((result (ignore-errors
                   (eglot--request
                    (pedregal--current-server-wait)
                    :workspace/executeCommand
                    `(:command "pedregal.stopGraph"
                      :arguments [(:graph_id ,(plist-get graph :graph_id))]))))
         (ok (and (plist-get result :ok)
                  (not (eq (plist-get result :ok) :json-false)))))
    (if ok
        (progn
          (message "Stopped Pedregal graph %s" (plist-get graph :graph_id))
          t)
      (or (pedregal--stop-graph-by-port graph)
          (user-error "Failed to stop Pedregal graph: %s"
                      (or (plist-get result :error) "unknown error"))))))

(defun pedregal--graph-port (graph)
  "Return GRAPH's local port as a string."
  (or (when-let ((port (plist-get graph :port)))
        (format "%s" port))
      (when-let ((address (plist-get graph :server_address)))
        (when (string-match ":\\([0-9]+\\)\\'" address)
          (match-string 1 address)))))

(defun pedregal--stop-graph-by-port (graph)
  "Fallback stop for GRAPH by killing the process group listening on its port."
  (when-let ((port (pedregal--graph-port graph)))
    (let* ((pid-command (format "lsof -nP -t -iTCP:%s -sTCP:LISTEN | head -1" port))
           (pid (string-trim (shell-command-to-string pid-command)))
           (pgid (when (not (string-empty-p pid))
                   (string-trim
                    (shell-command-to-string
                     (format "ps -o pgid= -p %s" pid))))))
      (when (and pgid (not (string-empty-p pgid)))
        (call-process "kill" nil nil nil "-TERM" (format "-%s" pgid))
        (sleep-for 0.5)
        (when (string-match-p "\\S-"
                              (shell-command-to-string
                               (format "lsof -nP -t -iTCP:%s -sTCP:LISTEN" port)))
          (call-process "kill" nil nil nil "-KILL" (format "-%s" pgid)))
        (message "Stopped Pedregal graph %s by port %s"
                 (pedregal--graph-id graph)
                 port)
        t))))

(defun pedregal--reset-graph-start-button (graph)
  "Reset GRAPH's inline start button after the graph stops."
  (let ((overlay (plist-get graph :pedregal_overlay))
        (source-graph (or (plist-get graph :pedregal_source_graph) graph)))
    (when (and overlay (overlayp overlay) (overlay-buffer overlay))
      (pedregal--set-graph-button-state
       overlay
       (format " ▶ Start %s " (pedregal--graph-id source-graph))
       #'pedregal--button-start-graph
       source-graph))))

(defun pedregal--kill-graph-from-controls (graph)
  "Kill GRAPH, reset its inline button, and show stopped controls."
  (pedregal--stop-graph graph)
  (pedregal--reset-graph-start-button graph)
  (when-let ((controls (get-buffer "*Pedregal Graph*")))
    (quit-windows-on controls))
  (when-let* ((overlay (plist-get graph :pedregal_overlay))
              ((overlayp overlay))
              (source-buffer (overlay-buffer overlay)))
    (pop-to-buffer source-buffer))
  (message "Stopped Pedregal graph %s" (pedregal--graph-id graph)))

(defun pedregal--show-graph-controls (graph)
  "Show call/kill controls for running Pedregal GRAPH."
  (let ((buffer (get-buffer-create "*Pedregal Graph*")))
    (with-current-buffer buffer
      (read-only-mode -1)
      (fundamental-mode)
      (use-local-map (make-sparse-keymap))
      (erase-buffer)
      (insert "Pedregal Graph\n\n")
      (insert (format "Graph:   %s\n" (pedregal--graph-id graph)))
      (insert (format "Address: %s\n" (or (plist-get graph :server_address) "?")))
      (insert (format "Target:  %s\n" (or (plist-get graph :bazel_target) "?")))
      (when (plist-get graph :service)
        (insert (format "Service: %s/%s\n"
                        (plist-get graph :service)
                        (or (plist-get graph :method) "?"))))
      (insert (format "Status:  %s\n" (or (plist-get graph :status) "running")))
      (insert (format "Logs:    %s\n\n" (or (plist-get graph :log_path) "?")))
      (if (string= (plist-get graph :status) "stopped")
          (insert "Stopped.")
        (insert-text-button
         "[ Call ]"
         'action (lambda (_button) (pedregal--open-graph-request-buffer graph))
         'follow-link t
         'help-echo "Open a request JSON buffer for this graph")
        (insert "  ")
        (insert-text-button
         "[ Kill ]"
         'action (lambda (_button)
                   (pedregal--kill-graph-from-controls graph))
         'follow-link t
         'help-echo "Stop this local graph process"))
      (goto-char (point-min))
      (local-set-key (kbd "c") (lambda () (interactive) (pedregal--open-graph-request-buffer graph)))
      (local-set-key
       (kbd "k")
       (lambda ()
         (interactive)
         (pedregal--kill-graph-from-controls graph)))
      (local-set-key (kbd "q") #'quit-window)
      (when (fboundp 'evil-local-set-key)
        (evil-local-set-key
         'normal (kbd "c")
         (lambda () (interactive) (pedregal--open-graph-request-buffer graph)))
        (evil-local-set-key
         'normal (kbd "k")
         (lambda ()
           (interactive)
           (pedregal--kill-graph-from-controls graph)))
        (evil-local-set-key 'normal (kbd "q") #'quit-window))
      (read-only-mode 1))
    (display-buffer buffer)
    buffer))

(defun pedregal-call-running-graph ()
  "Call a running Pedregal graph with JSON."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (pedregal--open-graph-request-buffer (pedregal--choose-running-graph))))

(defun pedregal-stop-running-graph ()
  "Stop a running Pedregal graph."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (pedregal--stop-graph (pedregal--choose-running-graph))))

(defun pedregal-start-graph ()
  "Pick a Pedregal graph and start it locally."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (let* ((graphs (pedregal--list-graphs-wait))
           (candidates (mapcar (lambda (graph)
                                 (cons (pedregal--graph-candidate-label graph) graph))
                               graphs)))
      (if (not candidates)
          (user-error "No Pedregal graphs available yet; indexing may still be running")
        (let ((choice (completing-read "Pedregal graph: " candidates nil t)))
          (unless (string-empty-p choice)
            (pedregal--configure-and-start-selected-graph
             (cdr (assoc choice candidates)))))))))

(defun pedregal-start-tunnel ()
  "Start a Pedregal devbox tunnel."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (pedregal--start-tunnel
     (completing-read "Devbox cell: " '("usw2" "euw1" "cell1") nil nil nil nil "usw2"))))

(defun pedregal-eglot-ensure ()
  "Auto-start pedregal-lsp for files in the Pedregal checkout."
  (when (pedregal-buffer-p)
    (pedregal--start-eglot t)))

(add-hook 'find-file-hook #'pedregal-eglot-ensure)
(add-hook 'after-change-major-mode-hook #'pedregal-eglot-ensure)
(add-hook 'find-file-hook #'pedregal-graph-buttons-ensure)
(add-hook 'after-save-hook #'pedregal-graph-buttons-ensure)

(map! :leader :desc "Start Pedregal LSP" "c P" #'pedregal-eglot)
(map! :leader :desc "Start Pedregal LSP" "C P" #'pedregal-eglot)
(map! :leader :desc "Start Pedregal graph" "c G" #'pedregal-start-graph)
(map! :leader :desc "Start Pedregal graph" "C G" #'pedregal-start-graph)
(map! :leader :desc "Start Pedregal devbox tunnel" "c T" #'pedregal-start-tunnel)
(map! :leader :desc "Start Pedregal devbox tunnel" "C T" #'pedregal-start-tunnel)
(map! :leader :desc "Refresh Pedregal graph buttons" "c B" #'pedregal-refresh-graph-buttons)
(map! :leader :desc "Refresh Pedregal graph buttons" "C B" #'pedregal-refresh-graph-buttons)
(map! :leader :desc "List running Pedregal graphs" "c L" #'pedregal-list-running-graphs)
(map! :leader :desc "List running Pedregal graphs" "C L" #'pedregal-list-running-graphs)
(map! :leader :desc "Call running Pedregal graph" "c X" #'pedregal-call-running-graph)
(map! :leader :desc "Call running Pedregal graph" "C X" #'pedregal-call-running-graph)
(map! :leader :desc "Stop running Pedregal graph" "c K" #'pedregal-stop-running-graph)
(map! :leader :desc "Stop running Pedregal graph" "C K" #'pedregal-stop-running-graph)
(map! :leader :desc "Reindex Pedregal" "c R" #'pedregal-reindex)
(map! :leader :desc "Reindex Pedregal" "C R" #'pedregal-reindex)

;;; Go sugar mode
(load! "lisp/pedregal-sugar-mode")
(add-hook 'go-ts-mode-hook #'pedregal-sugar-mode)

;; Fold `if err != nil` boilerplate
(after! go-mode
  (defvar-local go--errcheck-overlays nil)

  (defun go--errcheck-clear ()
    (mapc #'delete-overlay go--errcheck-overlays)
    (setq go--errcheck-overlays nil))

  (defun go--errcheck-apply ()
    (go--errcheck-clear)
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^[\t ]*if err != nil {" nil t)
        (let* ((block-start (line-beginning-position))
               (brace-pos   (1- (point)))
               (block-end   (save-excursion (goto-char brace-pos) (forward-sexp) (point))))
          (let ((ov (make-overlay block-start block-end)))
            (overlay-put ov 'display (propertize "if err != nil { … }" 'face 'shadow))
            (overlay-put ov 'evaporate t)
            (push ov go--errcheck-overlays))))))

  (define-minor-mode go-errcheck-fold-mode
    "Fold `if err != nil` boilerplate into a single dim line."
    :lighter " ↩"
    (if go-errcheck-fold-mode
        (progn (go--errcheck-apply)
               (add-hook 'after-save-hook #'go--errcheck-apply nil t))
      (go--errcheck-clear)
      (remove-hook 'after-save-hook #'go--errcheck-apply t)))

  (map! :map go-mode-map :localleader "e" #'go-errcheck-fold-mode))

;;; Pi AI
(defconst my/pi-fff-mode "tools-and-ui")
(setenv "PI_FFF_MODE" my/pi-fff-mode)

(setenv "PORTKEY_API_KEY" "QXPSJKvQa01sHTFJNePh4Ph+ltc9")

(defun pi--render-prompt (buf input)
  (with-current-buffer buf
    (erase-buffer)
    (insert (propertize " ⚡ " 'face '(:foreground "#7272FF" :weight bold)))
    (insert input)
    (insert (propertize "▌" 'face '(:foreground "#7272FF"))))
  (posframe-show buf
                 :poshandler #'posframe-poshandler-frame-center
                 :width (max 60 (+ (length input) 10))
                 :height 1
                 :left-fringe 12 :right-fringe 12
                 :background-color "#17161C"
                 :foreground-color "#ECEBF0"
                 :internal-border-width 12
                 :border-width 1
                 :border-color "#7272FF"))

(defun pi--read-instruction ()
  (require 'posframe)
  (let* ((buf (get-buffer-create " *pi-prompt*"))
         (input ""))
    (pi--render-prompt buf input)
    (unwind-protect
        (cl-loop
         (let ((key (read-key)))
           (cond
            ((memq key '(return ?\r))           (cl-return input))
            ((memq key '(?\C-g escape))         (posframe-delete buf) (keyboard-quit))
            ((memq key '(backspace ?\C-h deletechar))
             (setq input (if (> (length input) 0) (substring input 0 -1) "")))
            ((and (characterp key) (>= key 32)) (setq input (concat input (char-to-string key)))))
           (pi--render-prompt buf input)))
      (posframe-delete buf))))

(defvar pi--queue nil)
(defvar pi--running nil)
(defvar pi--current-proc nil)
(defconst pi--queue-max 50)
(defvar pi--spinner-frames ["⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏"])
(defvar pi--spinner-index 0)
(defvar pi--spinner-timer nil)

(defun pi--spinner-start ()
  (setq pi--spinner-index 0)
  (when pi--spinner-timer (cancel-timer pi--spinner-timer))
  (setq pi--spinner-timer
        (run-with-timer 0 0.1
                        (lambda ()
                          (setq pi--spinner-index (mod (1+ pi--spinner-index) (length pi--spinner-frames)))
                          (let ((q (length pi--queue)))
                            (message "%s Pi… (C-g to cancel)%s"
                                     (aref pi--spinner-frames pi--spinner-index)
                                     (if (> q 0) (format " [+%d queued]" q) "")))))))

(defun pi--spinner-stop ()
  (when pi--spinner-timer (cancel-timer pi--spinner-timer) (setq pi--spinner-timer nil)))

(defun pi--make-shimmer (buf start end)
  (let* ((ov (make-overlay start end buf))
         (shades ["#2D2C36" "#3A3943" "#474651" "#3A3943"])
         (idx 0)
         (timer (run-with-timer 0 0.12
                                (lambda ()
                                  (when (overlay-buffer ov)
                                    (setq idx (mod (1+ idx) (length shades)))
                                    (overlay-put ov 'face `(:background ,(aref shades idx))))))))
    (overlay-put ov 'pi-shimmer t)
    (overlay-put ov 'pi-timer timer)
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (add-text-properties start end '(read-only t pi-locked t))))
    ov))

(defun pi--remove-shimmer (ov buf start end)
  (when (overlayp ov)
    (when-let ((timer (overlay-get ov 'pi-timer))) (cancel-timer timer))
    (delete-overlay ov))
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (remove-text-properties start end '(read-only nil pi-locked nil))))))

(defun pi--enqueue (fn)
  (if (>= (length pi--queue) pi--queue-max)
      (message "Pi: queue full (max %d)" pi--queue-max)
    (setq pi--queue (append pi--queue (list fn)))
    (pi--process-next)))

(defun pi--process-next ()
  (if (and pi--queue (not pi--running))
      (progn (setq pi--running t) (pi--spinner-start) (funcall (pop pi--queue)))
    (unless pi--running (pi--spinner-stop) (message "Pi: done."))))

(defun pi--revert-stale-buffers ()
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and buffer-file-name (not (buffer-modified-p))
                 (file-exists-p buffer-file-name)
                 (not (verify-visited-file-modtime buf)))
        (revert-buffer t t t)))))

(defun pi--finish ()
  (setq pi--running nil pi--current-proc nil)
  (pi--revert-stale-buffers)
  (pi--process-next))

(defun pi-cancel ()
  (interactive)
  (when pi--current-proc (delete-process pi--current-proc))
  (setq pi--queue nil)
  (pi--spinner-stop)
  (setq pi--running nil pi--current-proc nil)
  (message "Pi: cancelled."))

(defun pi--project-root ()
  (or (when (project-current) (project-root (project-current)))
      default-directory))

(defvar pi-output-buffer-name "*pi*")
(defvar pi-output-window-height 0.33)
(defvar pi-output-text-family "Inter Variable")
(defvar pi-output-text-size 10)
(defvar pi-output-heading-1-size 12)
(defvar pi-output-heading-2-size 11)
(defvar pi-output-heading-3-size 10)
(defvar pi-output-code-size 9)
(defvar pi-output-inline-code-size 8)
(defvar pi-output-markup-size 9)
(defvar pi-output-quote-size 10)
(defvar pi-output-link-size 10)
(defvar pi-output-metadata-size 9)
(defvar pi-output-table-size 9)

(defun pi--font-height (point-size)
  (* point-size 10))

(defun pi--font-face (family point-size)
  `(:height ,(pi--font-height point-size)
    :family ,family))

(defun pi--remap-output-face (face family point-size)
  (push `(,face ,(pi--font-face family point-size) ,face)
        face-remapping-alist))

(defun pi--remap-output-faces ()
  (setq-local face-remapping-alist nil)
  (dolist (face '(default
                  solaire-default-face
                  markdown-header-face
                  markdown-header-face-4
                  markdown-header-face-5
                  markdown-header-face-6
                  markdown-bold-face
                  markdown-italic-face
                  markdown-strike-through-face
                  markdown-line-break-face
                  markdown-gfm-checkbox-face
                  markdown-highlight-face))
    (pi--remap-output-face face pi-output-text-family pi-output-text-size))
  (pi--remap-output-face 'markdown-header-face-1 pi-output-text-family pi-output-heading-1-size)
  (pi--remap-output-face 'markdown-header-face-2 pi-output-text-family pi-output-heading-2-size)
  (pi--remap-output-face 'markdown-header-face-3 pi-output-text-family pi-output-heading-3-size)
  (dolist (face '(markdown-markup-face
                  markdown-header-rule-face
                  markdown-header-delimiter-face
                  markdown-list-face
                  markdown-reference-face
                  markdown-footnote-marker-face
                  markdown-hr-face))
    (pi--remap-output-face face pi-output-text-family pi-output-markup-size))
  (pi--remap-output-face 'markdown-blockquote-face pi-output-text-family pi-output-quote-size)
  (dolist (face '(markdown-link-face
                  markdown-missing-link-face
                  markdown-url-face
                  markdown-plain-url-face
                  markdown-link-title-face))
    (pi--remap-output-face face pi-output-text-family pi-output-link-size))
  (dolist (face '(markdown-code-face
                  markdown-pre-face
                  markdown-language-keyword-face
                  markdown-language-info-face
                  markdown-math-face
                  markdown-html-tag-name-face
                  markdown-html-tag-delimiter-face
                  markdown-html-attr-name-face
                  markdown-html-attr-value-face
                  markdown-html-entity-face))
    (pi--remap-output-face face "Berkeley Mono" pi-output-code-size))
  (pi--remap-output-face 'markdown-inline-code-face "Berkeley Mono" pi-output-inline-code-size)
  (pi--remap-output-face 'markdown-table-face "Berkeley Mono" pi-output-table-size)
  (dolist (face '(markdown-footnote-text-face
                  markdown-comment-face
                  markdown-metadata-key-face
                  markdown-metadata-value-face))
    (pi--remap-output-face face pi-output-text-family pi-output-metadata-size)))

(defun pi--shrink-code (start end point-size &optional code-block)
  (let ((ov (make-overlay start end)))
    (overlay-put ov 'pi-code t)
    (when code-block
      (overlay-put ov 'pi-code-block t))
    (overlay-put ov 'face (pi--font-face "Berkeley Mono" point-size))))

(defun pi--shrink-code-block (start end)
  (pi--shrink-code start end pi-output-code-size t))

(defun pi--shrink-code-blocks ()
  (save-excursion
    (goto-char (point-min))
    (while (re-search-forward "^```.*\n" nil t)
      (let ((start (match-beginning 0)))
        (if (re-search-forward "^```\\s-*$" nil t)
            (pi--shrink-code-block start (match-end 0))
          (pi--shrink-code-block start (point-max)))))))

(defun pi--inside-code-block-p (position)
  (catch 'inside-code-block
    (dolist (ov (overlays-at position))
      (when (overlay-get ov 'pi-code-block)
        (throw 'inside-code-block t)))
    nil))

(defun pi--shrink-inline-code ()
  (save-excursion
    (goto-char (point-min))
    (while (re-search-forward "`[^`\n]+`" nil t)
      (unless (pi--inside-code-block-p (match-beginning 0))
        (pi--shrink-code (match-beginning 0)
                         (match-end 0)
                         pi-output-inline-code-size)))))

(defun pi--prepare-output-buffer (response)
  (let ((buf (get-buffer-create pi-output-buffer-name)))
    (with-current-buffer buf
      (erase-buffer)
      (insert response)
      (markdown-mode)
      (setq-local display-line-numbers nil)
      (display-line-numbers-mode -1)
      (setq-local line-spacing 0)
      (pi--remap-output-faces)
      (font-lock-flush)
      (remove-overlays (point-min) (point-max) 'pi-code t)
      (pi--shrink-code-blocks)
      (pi--shrink-inline-code)
      (goto-char (point-min)))
    buf))

(defun pi--display-output-buffer (buf)
  (display-buffer buf
                  `(display-buffer-in-side-window
                    (side . bottom)
                    (window-height . ,pi-output-window-height))))

(defun pi-prompt-region (start end)
  "Send selected region to Pi with a prompt, replace selection with result."
  (interactive "r")
  (let* ((file (buffer-file-name))
         (rel-file (if file (file-relative-name file (pi--project-root)) ""))
         (selection (buffer-substring-no-properties start end))
         (instruction (pi--read-instruction))
         (prompt (format "Edit this selection from `%s`:\n\n```\n%s\n```\n\nInstruction: %s\n\nRespond with ONLY a single markdown code block — the complete replacement. No explanation."
                         rel-file selection instruction))
         (buf (current-buffer))
         (marker-start (copy-marker start))
         (marker-end (copy-marker end t))
         (project-dir (pi--project-root)))
    (pi--enqueue
     (lambda ()
       (let* ((out (generate-new-buffer " *pi-region-out*"))
              (ov (pi--make-shimmer buf marker-start marker-end))
              (cmd (concat "cd " (shell-quote-argument project-dir)
                           (if file
                               (concat " && /opt/homebrew/bin/pi -p "
                                       (shell-quote-argument prompt)
                                       " @" (shell-quote-argument rel-file))
                             (concat " && /opt/homebrew/bin/pi -p "
                                     (shell-quote-argument prompt)))
                           " 2>&1")))
         (setq pi--current-proc
               (make-process
                :name "pi-region" :buffer out
                :command (list "sh" "-c" cmd)
                :sentinel (lambda (_proc event)
                            (pi--remove-shimmer ov buf marker-start marker-end)
                            (when (string= event "finished\n")
                              (let* ((raw (with-current-buffer out (buffer-string)))
                                     (clean (replace-regexp-in-string "\033\\[[0-9;]*[mK]" "" raw))
                                     (new-code (if (string-match "```[^\n]*\n\\(\\(?:.\\|\n\\)*?\\)```" clean)
                                                   (string-trim-right (match-string 1 clean))
                                                 (string-trim clean))))
                                (unless (string-empty-p new-code)
                                  (with-current-buffer buf
                                    (let ((inhibit-read-only t))
                                      (goto-char marker-start)
                                      (delete-region marker-start marker-end)
                                      (insert new-code))
                                    (when (bound-and-true-p lsp-mode)
                                      (lsp-on-change 0 0 0))))))
                            (kill-buffer out)
                            (pi--finish))
                :noquery t)))))))

(defun pi-ask ()
  "Ask Pi a question and show the answer in a popup buffer."
  (interactive)
  (let* ((question (pi--read-instruction))
         (project-dir (pi--project-root)))
    (pi--enqueue
     (lambda ()
       (let ((out (generate-new-buffer " *pi-ask-out*")))
         (make-process
          :name "pi-ask" :buffer out
          :command (list "sh" "-c"
                         (concat "cd " (shell-quote-argument project-dir)
                                 " && /opt/homebrew/bin/pi -p "
                                 (shell-quote-argument question)
                                 " 2>&1"))
          :sentinel (lambda (_proc event)
                      (unwind-protect
                          (if (not (string= event "finished\n"))
                              (message "Pi: process error")
                            (with-current-buffer out
                              (let ((response (buffer-string)))
                                (pi--display-output-buffer
                                 (pi--prepare-output-buffer response)))))
                        (kill-buffer out)
                        (pi--finish)))
          :noquery t))))))

(map! :v "g p"    #'pi-prompt-region)
(map! :n "C-g"    (lambda () (interactive) (if pi--running (pi-cancel) (keyboard-quit))))
(map! :n "s-p"    #'pi-ask)
(map! :i "s-p"    #'pi-ask)
(map! :leader
      (:prefix ("z" "pi")
       :desc "Pi ask"            :n "p" #'pi-ask
       :desc "Pi rewrite region" :v "i" #'pi-prompt-region))

;;; xwidget vimium
(use-package! xwidget-webkit-vimium
  :after xwidget
  :hook (xwidget-webkit-mode . xwidget-webkit-vimium-mode))

;;; Window splits
(map! :leader
      :desc "Vertical split"   "w /" #'evil-window-vsplit
      :desc "Horizontal split" "w -" #'evil-window-split)
(after! evil
  (define-key evil-window-map (kbd "v") nil)
  (define-key evil-window-map (kbd "s") nil))

;;; Org
(setq org-directory "~/org/")

(defun my/org-compose-src-block-delimiter (limit)
  "Display Org source block delimiters as compact labels before LIMIT."
  (let ((case-fold-search t))
    (when (re-search-forward
           (rx line-start
               (* blank)
               "#+"
               (group (or "begin_src" "end_src"))
               (? (+ blank) (group (+ (not (any blank "\n")))))
               (* nonl)
               line-end)
           limit
           t)
      (let* ((kind (downcase (match-string 1)))
             (language (match-string 2))
             (display (if (string= kind "begin_src")
                          (format "src %s" (or language "src"))
                        "end")))
        (add-text-properties
         (match-beginning 0)
         (match-end 0)
         `(display ,display face (:inherit shadow :family "Berkeley Mono" :height 0.82)))
        t))))

(defun my/org-refresh-pretties (&rest _)
  "Refresh Org compact display properties."
  (when (derived-mode-p 'org-mode)
    (remove-text-properties (point-min) (point-max) '(display nil composition nil))
    (font-lock-flush)))

(defun my/org-compact-source-blocks ()
  "Use compact labels for Org source block delimiters."
  (font-lock-add-keywords nil '((my/org-compose-src-block-delimiter)) 'append)
  (font-lock-flush))

(after! org
  (require 'org-tempo)
  (setq org-hide-emphasis-markers t
        org-pretty-entities t
        org-ellipsis "…"
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-edit-src-content-indentation 0
        org-src-preserve-indentation t
        org-tags-column -80
        org-auto-align-tags t
        org-agenda-files (list (expand-file-name "~/org"))
        org-agenda-start-on-weekday 1
        org-agenda-span 'week
        org-agenda-window-setup 'current-window
        org-log-done 'time
        org-log-into-drawer t)
  (setq org-agenda-custom-commands
        '(("w" "Full power weekly review"
           ((agenda ""
                    ((org-agenda-overriding-header "Calendar / scheduled / deadlines")
                     (org-agenda-start-day "+0d")))
            (todo "NEXT"
                  ((org-agenda-overriding-header "Next actions")))
            (todo "WAIT"
                  ((org-agenda-overriding-header "Waiting")))
            (tags-todo "+PRIORITY=\"A\""
                       ((org-agenda-overriding-header "High priority")))))))
  (setq org-capture-templates
        '(("t" "Task" entry
           (file+headline "~/org/inbox.org" "Tasks")
           "* TODO %?\nSCHEDULED: %t\n")
          ("n" "Note" entry
           (file+headline "~/org/inbox.org" "Notes")
           "* %?\n%U\n")))
  (dolist (template '(("ps" . "src purescript")
                      ("go" . "src go")
                      ("ts" . "src typescript")
                      ("sh" . "src shell")
                      ("mg" . "src markgraf")
                      ("q" . "quote")
                      ("e" . "example")))
    (add-to-list 'org-structure-template-alist template))
  (advice-add #'org-ctrl-c-ctrl-c :after #'my/org-refresh-pretties)
  (map! :leader
        :desc "Org capture" "o c" #'org-capture
        :desc "Calendar" "o m" #'calendar
        :desc "Agenda to Markdown" "o e" #'my/org-agenda-to-markdown))

;;; Export the agenda to a Markdown file on demand
(defun my/org-agenda-to-markdown (file &optional keys)
  "Write an agenda view to FILE as structured Markdown.

KEYS selects the `org-agenda' command to run (defaults to \"w\",
my weekly review).  Section headers become \"##\", day dates
become \"###\", and entries become markdown list items."
  (interactive
   (list (read-file-name "Write agenda (Markdown) to: "
                         "~/org/" nil nil
                         (format-time-string "agenda-%Y-%m-%d.md"))
         "w"))
  (let ((keys (or keys "w"))
        (org-agenda-sticky nil)
        (org-agenda-window-setup 'current-window)
        lines)
    (save-window-excursion
      (org-agenda nil keys)
      (let ((buf (get-buffer org-agenda-buffer-name)))
        (when buf
          (with-current-buffer buf
            (goto-char (point-min))
            (while (not (eobp))
              (let* ((bol (point))
                     (eol (save-excursion (end-of-line) (point)))
                     (text (buffer-substring-no-properties bol eol)))
                (cond
                 ((string-empty-p text)
                  (push "" lines))
                 ((get-text-property bol 'org-agenda-structural-header)
                  (push (concat "## " text) lines))
                 ((get-text-property bol 'org-agenda-date-header)
                  (push (concat "### " text) lines))
                 ((or (get-text-property bol 'org-hd-marker)
                      (get-text-property bol 'org-marker))
                  (push (concat "- "
                                (replace-regexp-in-string
                                 "\\`[ \t]+" "" text))
                        lines))
                 (t
                  (push text lines))))
              (forward-line 1))))))
    (if lines
        (progn
          (with-temp-file file
            (insert (concat "# Agenda — "
                            (format-time-string "%Y-%m-%d")
                            "\n\n"))
            (insert (string-join (nreverse lines) "\n"))
            (insert "\n"))
          (message "Markdown agenda written to %s" file))
      (user-error "No agenda buffer produced"))))

(use-package! org-modern
  :after org
  :hook (org-mode . org-modern-mode)
  :config
  (setq org-modern-hide-stars nil
        org-modern-keyword t
        org-modern-block-name t
        org-modern-table t
        ;; Bullet-journal checkboxes: dot •, in-progress ◔, check ✓
        org-modern-checkbox '((?X . "✓") (?- . "◔") (?\s . "•"))
        org-modern-tag nil
        ;; Don't use org-modern's word pills; glyphs are swapped in
        ;; `my/org-todo-glyph-font-lock' below so headlines read as
        ;; bullet-journal marks (• ◔ ◌ ◫ ◆ ✓ ✗) instead of "TODO".
        org-modern-todo nil))

;; Glyph-only todo keywords (bullet-journal style). The keyword word is
;; replaced with a single glyph via a `display' text property; the face
;; from org's own font-lock (`org-todo'/`+org-todo-cancel'/...) still
;; applies, so the glyph keeps its state color.
(defconst my/org-todo-glyphs
  '(("TODO" . "•")   ; open task
    ("STRT" . "◔")   ; in progress
    ("WAIT" . "⧗")   ; waiting on external (hourglass)
    ("HOLD" . "◫")   ; paused by me
    ("PROJ" . "◆")   ; project
    ("IDEA" . "✶")   ; unconfirmed notion
    ("DONE" . "✓")   ; completed
    ("KILL" . "✗"))  ; cancelled
  "Map of org todo keyword -> glyph shown in its place.")

(defun my/org-todo-glyph-font-lock (bound)
  "Font-lock matcher that swaps todo keywords for glyphs up to BOUND."
  (let ((regexp (format org-heading-keyword-regexp-format org-todo-regexp)))
    (catch 'done
      (while (re-search-forward regexp bound t)
        (let ((kwd (match-string-no-properties 2)))
          (when-let* ((glyph (cdr (assoc kwd my/org-todo-glyphs))))
            (let ((beg (match-beginning 2))
                  (end (match-end 2)))
              (put-text-property beg end 'display
                                  (propertize glyph 'face
                                              (get-text-property beg 'face))))
            (goto-char (match-end 0))))))))

(add-hook 'org-mode-hook
          (lambda ()
            (font-lock-add-keywords
             nil '((my/org-todo-glyph-font-lock (0 nil append))))))

;; `DONE' and `KILL' are finished states — the glyph (✓ or ✗) already
;; conveys the outcome, so the face doesn't need to add color or weight.
;; Map both to a plain face that inherits `default' (default foreground,
;; normal weight) instead of `org-done' (bold green) or `+org-todo-cancel'
;; (bold red). Doom's `org-todo-keyword-faces' only accepts a face symbol
;; or a color string, so we define a named face.
(defface my/org-done-plain
  '((t :inherit default))
  "Plain face for finished org todo keywords (DONE, KILL).
Uses the default foreground and weight — no green/red, no bold."
  :group 'org-faces)

(after! org
  (setq org-todo-keyword-faces
        `(("DONE" . my/org-done-plain)
          ("KILL" . my/org-done-plain)
          ,@(assoc-delete-all "DONE"
                              (assoc-delete-all "KILL" org-todo-keyword-faces)))))
(custom-set-faces!
  '(org-level-1 :height 1.18 :weight extra-bold :family "Berkeley Mono")
  '(org-level-2 :height 1.10 :weight bold       :family "Berkeley Mono")
  '(org-level-3 :height 1.04 :weight semi-bold  :family "Berkeley Mono")
  '(org-level-4 :height 1.00 :weight semi-bold  :family "Berkeley Mono")
  `(org-block :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  `(org-code :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  `(org-verbatim :family "Berkeley Mono" :background ,(doom-color 'bg-alt))
  `(org-block-begin-line :height 0.82 :foreground ,(doom-color 'base5) :background ,(doom-color 'bg-alt))
  `(org-block-end-line :height 0.82 :foreground ,(doom-color 'base5) :background ,(doom-color 'bg-alt)))

(when (fboundp 'my/org-writing-width)
  (remove-hook 'org-mode-hook #'my/org-writing-width))
(add-hook 'org-mode-hook #'my/org-compact-source-blocks)

(after! evil
  ;; Make `,` work as localleader everywhere (same as SPC m).
  ;; doom-leader-map is the SPC prefix keymap; m in it is the localleader prefix.
  (general-define-key
    :keymaps 'general-override-mode-map
    :states '(normal visual motion)
    (kbd ",") (lookup-key doom-leader-map (kbd "m"))))

(after! org
  ;; All keybindings under SPC m (and now ,) 
  (map! :map org-mode-map
        :localleader
        :desc "Agenda" "a" #'org-agenda
        :desc "Capture" "C" #'org-capture
        :desc "Calendar" "m" #'calendar
        :desc "Checkbox" "x" #'org-toggle-checkbox
        :desc "Timestamp" "." #'org-timestamp
        :desc "Timestamp inactive" "!" #'org-timestamp-inactive))

;;; Markgraf language server
(define-derived-mode markgraf-mode prog-mode "Markgraf"
  "Major mode for Markgraf source files.")
(add-to-list 'auto-mode-alist '("\\.markgraf\\'" . markgraf-mode))
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '(markgraf-mode . ("/Users/mark/code/markgraf-language-server/bin/markgraf-language-server.js"))))
(add-hook 'markgraf-mode-hook #'eglot-ensure)

;;; Markgraf Org previews
(add-to-list 'load-path "/Users/mark/code/org-markgraf")
(require 'org-markgraf)
(org-markgraf-setup)
(setq org-markgraf-inline-preview-width 720
      org-markgraf-inline-preview-height 360
      org-markgraf-inline-preview-show-controls nil
      org-markgraf-inline-preview-show-titles nil
      org-markgraf-preview-font-family "Ilisarniq, -apple-system, BlinkMacSystemFont, system-ui, sans-serif")
(after! org
  (map! :map org-mode-map
        :localleader
        :desc "Preview Markgraf side" "p" #'org-markgraf-preview-side-at-point
        :desc "Preview Markgraf inline" "i" #'org-markgraf-preview-inline-at-point
        :desc "Close Markgraf side preview" "q" #'org-markgraf-close-side-preview
        :desc "Clear Markgraf preview" "c" #'org-markgraf-clear-inline-preview-at-point
        :desc "Clear Markgraf previews" "C" #'org-markgraf-clear-inline-previews
        :desc "Refresh Markgraf buttons" "r" #'org-markgraf-refresh-preview-buttons)
  (evil-define-key* '(normal visual motion) org-mode-map
    (kbd ", p") #'org-markgraf-preview-side-at-point
    (kbd ", i") #'org-markgraf-preview-inline-at-point
    (kbd ", q") #'org-markgraf-close-side-preview
    (kbd ", c") #'org-markgraf-clear-inline-preview-at-point
    (kbd ", C") #'org-markgraf-clear-inline-previews
    (kbd ", r") #'org-markgraf-refresh-preview-buttons))

;;; PureScript / Alexandrite
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '(purescript-mode . ("purescript-alexandrite" "--stdio"))))
(add-hook 'purescript-mode-hook #'eglot-ensure)
(add-hook 'purescript-mode-hook
          (lambda ()
            (setq-local eglot-send-changes-idle-time 0.033)
            (setq-local electric-indent-inhibit t)))
(after! purescript-mode
  (map! :map purescript-mode-map
        :i "RET" #'purescript-newline-and-indent))

;; Ensure Go toolchain binaries (dlv, bufls, etc.) are on exec-path.
;; Emacs daemon launched outside a shell doesn't inherit ~/.zshrc PATH.
(add-to-list 'exec-path (expand-file-name "~/go/bin"))
(add-to-list 'exec-path "/usr/local/go/bin")
(setenv "PATH" (concat (expand-file-name "~/go/bin")
                       ":/usr/local/go/bin:"
                       (getenv "PATH")))


;; graph-runner build/test shortcuts (C-c g / C-c G)
(load! "lisp/gr")

;;; --- dape (DAP client) -------------------------------------------------
;; Replaces the old Delve-in-a-term-buffer workflow.  `SPC m D' (in a Go
;; buffer under ~/code/graph-runner) launches `dape' with the `gr' preset.
(use-package! dape
  :after go-mode
  :config
  ;; Info buffers stacked on the right, wider for locals.
  (setq dape-buffer-window-arrangement 'right)
  ;; `dlv debug ./cmd/gr' triggers a full Go build that can take 30s+
  ;; on a cold cache; the default 15s timeout is too short.
  (setq dape-request-timeout 120)
  ;; Toggle breakpoints from any buffer with mouse-1 in the fringe.
  (dape-breakpoint-global-mode +1)
  ;; Wipe built-in configs (bashdb, cpptools, debugpy, flutter, gdb, godot,
  ;; ruby, etc.) — keep only our own.
  (setq dape-configs nil)
  ;; Smaller fixed font in dape info buffers (locals, stack, etc.)
  (add-hook 'dape-info-parent-mode-hook
            (defun my/dape-small-font ()
              (buffer-face-set :height 90))
    )
  ;; Also apply to child modes (scope, watch, stack)
  (add-hook 'dape-info-scope-mode-hook
            (defun my/dape-scope-font ()
              (buffer-face-set :height 90)))
  (add-hook 'dape-info-stack-mode-hook
            (defun my/dape-stack-font ()
              (buffer-face-set :height 90)))
  ;; Don't truncate lines in info buffers — let them wrap
  (setq dape-info-variable-table-aligned t)
  ;; Make dape side windows wider (default is too narrow for locals)
  (add-to-list 'display-buffer-alist
               '("\\*dape-info.*\\*"
                 (display-buffer-in-side-window)
                 (side . right)
                 (window-width . 0.35)))
  ;; Use crisp Nerd Font icons in the margin instead of pixelated fringe bitmaps.
  ;; Symbols Nerd Font Mono is installed alongside Berkeley Mono.
  (setq dape-breakpoint-margin-string
        (propertize "\uf111" 'face
                    '(:family "Symbols Nerd Font Mono"
                      :inherit dape-breakpoint-face)))
  ;; Use margin instead of fringe for breakpoint indicators
  (setq-default left-fringe-width 0)
  ;; Small font in gr-run comint buffer
  (add-hook 'comint-mode-hook
            (defun my/comint-small-font ()
              (when (string-prefix-p "*gr-" (buffer-name))
                (buffer-face-set :height 110))))
  ;; Evil leader bindings under SPC d (debug prefix).
  (map! :leader
        :desc "Debug"                  :prefix "d"
        :desc "Start dape (gr-launch)"   "d" #'my/gr-launch
        :desc "Toggle breakpoint"       "b" #'dape-breakpoint-toggle
        :desc "Log breakpoint"          "l" #'dape-breakpoint-log
        :desc "Conditional breakpoint"  "C" #'dape-breakpoint-expression
        :desc "Hit-count breakpoint"    "H" #'dape-breakpoint-hits
        :desc "Function breakpoint"    "F" #'dape-breakpoint-function
        :desc "Remove breakpoint"      "B" #'dape-breakpoint-remove-at-point
        :desc "Clear all breakpoints"  "X" #'dape-breakpoint-remove-all
        :desc "Continue"               "c" #'dape-continue
        :desc "Next (step over)"       "n" #'dape-next
        :desc "Step into"              "i" #'dape-step-in
        :desc "Step out"               "o" #'dape-step-out
        :desc "Pause"                  "p" #'dape-pause
        :desc "Restart session"        "r" #'dape-restart
        :desc "Quit session"           "q" #'dape-quit
        :desc "Kill session"           "k" #'dape-kill
        :desc "Watch expression"       "w" #'dape-watch-dwim
        :desc "Evaluate expression"   "e" #'dape-evaluate-expression
        :desc "Stack frame up"         "u" #'dape-stack-select-up
        :desc "Stack frame down"       "j" #'dape-stack-select-down))

;;; treemacs: tolerate non-project buffers ------------------------------------
;; Doom's `+treemacs/toggle' only checks the *current* buffer's project. When
;; invoked from the dashboard, *scratch*, or *Messages* (whose default-directory
;; is ~), detection returns home/nil and it restores the last treemacs session
;; instead of the repo you're working in. This override falls back to the most
;; recent file-visiting buffer's project before giving up.

(defun my/treemacs-project-root ()
  "Find a project root for the current context.
Prefer the current buffer's project; if that resolves to nil or home, use the
most recently visited file buffer's project root."
  (or (let ((p (treemacs--find-current-user-project)))
        (and p (not (file-equal-p p "~")) p))
      (cl-loop for buf in (buffer-list)
               for file = (buffer-local-value 'buffer-file-name buf)
               when (and file (file-exists-p file))
               thereis (let ((default-directory (file-name-directory file)))
                         (when-let ((proj (project-current)))
                           (project-root proj))))))

(defun +treemacs/toggle ()
  "Initialize or toggle treemacs, tolerating non-project buffers.
Overrides Doom's default: instead of restoring the last treemacs session when
the current buffer has no project, fall back to the most recent file buffer's
project root."
  (interactive)
  (require 'treemacs)
  (pcase (treemacs-current-visibility)
    (`visible (delete-window (treemacs-get-local-window)))
    (_ (if-let ((root (my/treemacs-project-root)))
           (let ((default-directory root))
             (treemacs-add-and-display-current-project-exclusively))
         (message "No project in any live buffer; opening last treemacs session")
         (treemacs)))))

;;; pi-coding-agent — start/focus the session from anywhere.
;; Uses the `SPC a` (AI) prefix, which is free in this config.
;; Ensure autoloads are registered even after a bare config reload
;; (straight only loads them at daemon startup).
(unless (commandp 'pi-coding-agent)
  (load "pi-coding-agent-autoloads" nil t))
(map! :leader
      (:prefix-map ("a" . "ai")
       (:prefix ("i" . "pi")
        :desc "Start / focus session"   "a" #'pi-coding-agent
        :desc "Send prompt"            "s" #'pi-coding-agent-send
        :desc "Abort"                  "k" #'pi-coding-agent-abort
        :desc "Toggle session windows" "t" #'pi-coding-agent-toggle
        :desc "New session"            "n" #'pi-coding-agent-new-session
        :desc "Resume a session"        "r" #'pi-coding-agent-resume-session
        :desc "Open session file"      "o" #'pi-coding-agent-open-session-file
        :desc "Compact context"        "c" #'pi-coding-agent-compact
        :desc "Fork from prompt"        "f" #'pi-coding-agent-fork
        :desc "Export to HTML"         "e" #'pi-coding-agent-export-html
        :desc "Reload pi process"      "R" #'pi-coding-agent-reload
        :desc "Menu"                   "m" #'pi-coding-agent-menu
        :desc "Install grammars"       "g" #'pi-coding-agent-install-grammars)))
;;; agent-shell (OMP via ACP) — see `SPC a o' after agent-shell is loaded
(after! agent-shell
  (map! :leader :desc "OMP agent" "a o" #'agent-shell)
  ;; Compact icon-based status/kind labels (✓, ▶, ✗) instead of word labels.
  (setq agent-shell-status-kind-label-function
        #'agent-shell--inverse-icon-status-kind-label)
  ;; Shrink the shell buffer to a tiny font, matching the pi-coding-agent chat.
  ;; `default' :height cascades to the agent-shell-* faces, which all inherit
  ;; font-lock-* faces (no explicit :height), so most things shrink together.
  (defun my/agent-shell-tiny-font ()
    "Shrink `default' face in agent-shell buffers."
    (face-remap-add-relative 'default :height 100)) ; ~10pt from a 14pt base
  (add-hook 'agent-shell-mode-hook #'my/agent-shell-tiny-font))

;; Enter sends the prompt; S-RET / C-j insert a newline.
;; Local-leader (`,`) mirrors the most common actions.
(after! pi-coding-agent
  (map! :map pi-coding-agent-input-mode-map
        :i "RET"      #'pi-coding-agent-send
        :i "<return>" #'pi-coding-agent-send
        :i "S-RET"   #'(lambda () (interactive) (insert "\n"))
        :i "<S-return>" #'(lambda () (interactive) (insert "\n"))
        :i "C-j"      #'(lambda () (interactive) (insert "\n")))
  (define-key pi-coding-agent-input-mode-map (kbd ", s") #'pi-coding-agent-send)
  (define-key pi-coding-agent-input-mode-map (kbd ", k") #'pi-coding-agent-abort)
  (define-key pi-coding-agent-chat-mode-map   (kbd ", s") #'pi-coding-agent-send)
  (define-key pi-coding-agent-chat-mode-map   (kbd ", k") #'pi-coding-agent-abort))

;;; Rainbow delimiters — colourised bracket matching
(add-hook 'prog-mode-hook #'rainbow-delimiters-mode)
(add-hook 'text-mode-hook #'rainbow-delimiters-mode)

;;; pi-coding-agent — shrink the chat buffer to a tiny font.
;; The chat mode derives from `md-ts-mode', so the pretty Markdown
;; rendering stays; only the base face height is remapped per buffer.
(defun my/pi-chat-tiny-font ()
  "Shrink `default' face in pi-coding-agent chat buffers."
  (face-remap-add-relative 'default :height 100)) ; ~10pt from a 14pt base
(add-hook 'pi-coding-agent-chat-mode-hook #'my/pi-chat-tiny-font)

;;; Validate config.el *before* a reload/restart can wedge the daemon.
;;; `check-parens' on `after-save-hook' only helps for manual edits and
;;; only notifies after the broken file is already on disk, so AI edits
;; (which write straight to disk) slip past it.  This guard runs
;; `check-parens' on `doom-user-dir'/config.el before `doom/reload' or
;; `my/restart-emacs-daemon' proceeds, and aborts if unbalanced — leaving
;; the daemon on the last-known-good config instead of a half-loaded one.
(defun my/validate-config-parens ()
  "Signal if `config.el' has unbalanced parens; return nil otherwise.
Reports the offending line in the error message so you can jump to it."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" doom-user-dir))
    (emacs-lisp-mode)
    (goto-char (point-min))
    (condition-case e
        (progn (check-parens) nil)
      (error
       (let ((line (line-number-at-pos (point))))
         (error "config.el:%d: %s — reload aborted to keep the daemon stable"
                line (cadr e)))))))

(add-hook 'doom-before-reload-hook #'my/validate-config-parens)
