;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;;; Identity
(setq user-full-name "Mark Eibes"
      user-mail-address "mark.eibes@wolt.com")

;;; Theme & fonts
(add-to-list 'custom-theme-load-path (expand-file-name "themes/" doom-user-dir))
(setq doom-theme 'doom-wilmersdorf)

(setq doom-font              (font-spec :family "Berkeley Mono" :size 14)
      doom-symbol-font       (font-spec :family "Berkeley Mono" :size 14)
      doom-variable-pitch-font (font-spec :family "Inter Variable" :size 14))
(setq-default line-spacing 0.15)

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
  '(markdown-markup-face      :height 0.8))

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
  "Keep Markdown source text to a comfortable centered measure."
  (setq-local visual-fill-column-width 60)
  (setq-local visual-fill-column-center-text t)
  (visual-line-mode 1)
  (visual-fill-column-mode 1))


(after! markdown-mode
  (setq markdown-list-item-bullets '("❧"))
  (advice-add #'markdown-toggle-markup-hiding
              :after #'my/markdown-refresh-compact-pretties)
  (add-hook 'doom-after-reload-hook #'my/markdown-compact-pretties-open-buffers))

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
  (when (treemacs-get-local-buffer)
    (treemacs-kill-buffer))
  (treemacs))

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

;;; Nova child frames for Vertico and Corfu
(use-package! nova
  :defer t
  :config
  (setq nova-border-size 1
        nova-radius-x 12
        nova-radius-y 12
        nova-background-color (face-attribute 'default :background nil t)
        nova-border-color (doom-color 'base4)
        nova-title-color (doom-color 'fg)
        nova-title-background-color (doom-color 'bg-alt)))

(use-package! nova-vertico
  :when (display-graphic-p)
  :after (vertico vertico-posframe nova)
  :config
  (setq nova-vertico-depth-2-max-width 120
        nova-vertico-deep-depth-max-width 120)
  (nova-vertico-mode 1))

(use-package! nova-corfu
  :when (display-graphic-p)
  :after (corfu orderless nova)
  :config
  (nova-corfu-mode 1))

(use-package! nova-corfu-popupinfo
  :when (display-graphic-p)
  :after (corfu nova-corfu)
  :config
  (nova-corfu-popupinfo-mode 1))

;;; Daemon
(add-hook 'server-after-make-frame-hook #'raise-frame)
(require 'server)
(unless (server-running-p) (server-start))

(defun my/restart-emacs-daemon ()
  (interactive)
  (start-process "emacs-restart" nil "sh" "-c"
                 "sleep 1 && emacs --daemon && emacsclient -n -c")
  (kill-emacs))
(map! :leader :desc "Restart Emacs daemon" "q R" #'my/restart-emacs-daemon)

;;; LSP
(setq lsp-tailwindcss-skip-config-check t)
(with-eval-after-load 'lsp-mode
  (setq lsp-file-watch-threshold 500
        lsp-enable-file-watchers nil
        lsp-restart 'interactive))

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
(add-to-list 'treesit-language-source-alist
             '(typescript "https://github.com/tree-sitter/tree-sitter-typescript" "master" "typescript/src"))
(add-to-list 'treesit-language-source-alist
             '(tsx "https://github.com/tree-sitter/tree-sitter-typescript" "master" "tsx/src"))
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

(defun pedregal-list-running-graphs ()
  "Show running Pedregal graphs."
  (interactive)
  (with-current-buffer (pedregal--command-buffer)
    (unless (pedregal--eglot-active-p)
      (pedregal--start-eglot nil))
    (let ((graphs (pedregal--running-graphs)))
      (if (not graphs)
          (message "No Pedregal graphs are running in this LSP session")
        (with-current-buffer (get-buffer-create "*Pedregal Running Graphs*")
          (erase-buffer)
          (dolist (graph graphs)
            (insert (pedregal--running-graph-label graph) "\n"))
          (goto-char (point-min))
          (display-buffer (current-buffer)))))))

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
    (insert "Command:\n" (or (plist-get result :command) "") "\n\n")
    (insert "STDOUT:\n" (or (plist-get result :stdout) "") "\n\n")
    (insert "STDERR:\n" (or (plist-get result :stderr) "") "\n")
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
                   (when (yes-or-no-p
                          (format "Kill Pedregal graph %s? "
                                  (pedregal--graph-id graph)))
                     (pedregal--kill-graph-from-controls graph)))
         'follow-link t
         'help-echo "Stop this local graph process"))
      (goto-char (point-min))
      (local-set-key (kbd "c") (lambda () (interactive) (pedregal--open-graph-request-buffer graph)))
      (local-set-key
       (kbd "k")
       (lambda ()
         (interactive)
         (when (yes-or-no-p
                (format "Kill Pedregal graph %s? " (pedregal--graph-id graph)))
           (pedregal--kill-graph-from-controls graph))))
      (local-set-key (kbd "q") #'quit-window)
      (when (fboundp 'evil-local-set-key)
        (evil-local-set-key
         'normal (kbd "c")
         (lambda () (interactive) (pedregal--open-graph-request-buffer graph)))
        (evil-local-set-key
         'normal (kbd "k")
         (lambda ()
           (interactive)
           (when (yes-or-no-p
                  (format "Kill Pedregal graph %s? " (pedregal--graph-id graph)))
             (pedregal--kill-graph-from-controls graph))))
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
            (pedregal--start-selected-graph
             (cdr (assoc choice candidates)))))))))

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
                                (with-current-buffer (get-buffer-create "*pi*")
                                  (erase-buffer) (insert response)
                                  (markdown-mode) (goto-char (point-min)))
                                (display-buffer "*pi*" '(display-buffer-in-side-window
                                                         (side . bottom)
                                                         (window-height . 0.4))))))
                        (kill-buffer out)
                        (pi--finish)))
          :noquery t))))))

(map! :v "g p"    #'pi-prompt-region)
(map! :n "C-g"    (lambda () (interactive) (if pi--running (pi-cancel) (keyboard-quit))))
(map! :n "s-p"    #'pi-ask)
(map! :i "s-p"    #'pi-ask)
(map! :leader
      (:prefix ("z" . "pi")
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
        :desc "Org agenda" "o a" #'org-agenda
        :desc "Org capture" "o c" #'org-capture
        :desc "Calendar" "o m" #'calendar))

(use-package! org-modern
  :after org
  :hook (org-mode . org-modern-mode)
  :config
  (setq org-modern-hide-stars nil
        org-modern-keyword t
        org-modern-block-name t
        org-modern-table t
        org-modern-checkbox '((?X . "[x]") (?- . "[-]") (?\s . "[ ]"))
        org-modern-tag nil
        org-modern-todo nil))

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

(after! org
  (map! :map org-mode-map
        :localleader
        :desc "Agenda" "a" #'org-agenda
        :desc "Capture" "C" #'org-capture
        :desc "Calendar" "m" #'calendar
        :desc "Toggle checkbox" "x" #'org-toggle-checkbox)
  (evil-define-key* '(normal visual motion) org-mode-map
    (kbd ", a") #'org-agenda
    (kbd ", m") #'calendar
    (kbd ", x") #'org-toggle-checkbox))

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
               '(purescript-mode . ("purescript-alexandrite" "--stdio" "--diagnostics-on-change"))))
(add-hook 'purescript-mode-hook #'eglot-ensure)
(add-hook 'purescript-mode-hook
          (lambda ()
            (setq-local eglot-send-changes-idle-time 0.05)
            (setq-local electric-indent-inhibit t)))
(after! purescript-mode
  (map! :map purescript-mode-map
        :i "RET" #'purescript-newline-and-indent))
