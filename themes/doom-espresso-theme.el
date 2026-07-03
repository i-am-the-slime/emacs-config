;;; doom-espresso-theme.el --- Port of Espresso "Tutti Colori" for Mac OS X -*- lexical-binding: t; no-byte-compile: t; -*-
;;
;; Author: Mark Eibes
;; Source: Espresso editor by MacRabbit, default theme "Tutti Colori"
;; Original Emacs port: Martin Kühl <https://github.com/mkhl/color-theme-espresso>
;;
;;; Commentary:
;;  A light theme ported from the Espresso (MacRabbit) editor's default
;;  "Tutti Colori" theme. Black ink on white paper, with a tight
;;  violet-purple keyword family, a single amber warm accent for strings,
;;  and sage-green for types/variables. Each token type optionally sits on
;;  a barely-there tinted "paper" wash.
;;
;;; Code:

(require 'doom-themes)


;;
;;; Variables

(defgroup doom-espresso-theme nil
  "Options for the `doom-espresso' theme."
  :group 'doom-themes)

(defcustom doom-espresso-tinted-washes t
  "If non-nil, token types get a barely-there tinted background wash
(like the original Espresso editor). Set to nil for a flat white look."
  :group 'doom-espresso-theme
  :type 'boolean)

(defcustom doom-espresso-padded-modeline doom-themes-padded-modeline
  "If non-nil, adds padding to the mode-line. Can be an integer to
determine the exact padding."
  :group 'doom-espresso-theme
  :type '(choice integer boolean))


;;
;;; Theme definition

(def-doom-theme doom-espresso
  "A light theme ported from Espresso's Tutti Colori."

  ;; name        default   256       16
  ((bg         '("#FAFAF5" "#ffffff" "white"        ))  ; faint warm off-white, not stark
   (bg-alt     '("#F7F7F7" "#e4e4e4" "brightwhite"  ))  ; fringe
   (base0      '("#F5F5F5" "#e4e4e4" "brightwhite"  ))
   (base1      '("#EEEEEE" "#cccccc" "brightblack"  ))  ; line highlight
   (base2      '("#E8E8E8" "#cccccc" "brightblack"  ))  ; modeline bg
   (base3      '("#DDDDDD" "#c0c0c0" "brightblack"  ))
   (base4      '("#CCCCCC" "#b0b0b0" "brightblack"  ))
   (base5      '("#AAAAAA" "#a0a0a0" "brightblack"  ))  ; invisibles / comments-faint
   (base6      '("#7F7F7F" "#7f7f7f" "brightblack"  ))  ; comment grey
   (base7      '("#434343" "#434343" "brightblack"  ))  ; preprocessor
   (base8      '("#000000" "#000000" "black"        ))
   (fg-alt     '("#434343" "#444444" "black"        ))
   (fg         '("#000000" "#000000" "black"        ))

   ;; Syntax accents — the Espresso Tutti Colori palette
   (grey       base5)
   (red        '("#F93232" "#FF5555" "red"          ))  ; errors / warnings
   (orange     '("#BC670F" "#BB6600" "brightred"    ))  ; strings (burnt amber)
   (green      '("#699D36" "#669900" "green"        ))  ; types (sage)
   (teal       '("#1A93AE" "#11a3a3" "brightgreen"  ))  ; doc / urls
   (yellow     '("#E69A4C" "#dd8844" "yellow"       ))  ; numbers
   (blue       '("#626FC9" "#6266cc" "brightblue"   ))  ; builtins (periwinkle)
   (light-blue '("#5FAFEF" "#5fafef" "blue"         ))
   (dark-blue  '("#2F6F9F" "#2f6f9f" "blue"          ))  ; HTML tags
   (magenta    '("#7653C1" "#9966cc" "magenta"      ))  ; constants (purple)
   (violet     '("#6700B9" "#6600bb" "brightmagenta"))  ; keywords (deep violet)
   (cyan       '("#4E279A" "#4a2799" "brightcyan"   ))  ; functions (royal purple)
   (dark-cyan  '("#3A1D72" "#3a1d72" "cyan"          ))
   (dark-green '("#7B8C4D" "#778844" "green"         ))  ; variables (olive)

   ;; Tinted paper washes for token types
   (string-wash     '("#FFFDF7" nil nil))   ; warm cream
   (constant-wash   '("#F3F2FF" nil nil))   ; lavender
   (doc-wash        '("#F4F9FE" nil nil))   ; ice blue
   (warning-wash    '("#FBE9AD" nil nil))   ; pale amber

   ;; face categories -- required for all themes
   (highlight      '("#FBE9AD" nil nil))   ; soft amber wash for search highlights
   (vertical-bar   base2)
   (selection      '("#C9D0D9" nil nil))   ; cool grey selection
   (builtin        blue)
   (comments       base6)
   (doc-comments   teal)
   (constants      magenta)
   (functions      cyan)
   (keywords       violet)
   (methods        cyan)
   (operators      fg-alt)
   (type           green)
   (strings        orange)
   (variables      dark-green)
   (numbers        yellow)
   (region         selection)
   (error          red)
   (warning        '("#E69A4C" nil nil))
   (success        green)
   (vc-modified    '("#E69A4C" nil nil))
   (vc-added       green)
   (vc-deleted     red)

   ;; custom categories
   (hidden     `(,(car bg) "black" "black"))
   (-modeline-pad
    (when doom-espresso-padded-modeline
      (if (integerp doom-espresso-padded-modeline)
          doom-espresso-padded-modeline
        4)))

   (modeline-fg     fg)
   (modeline-fg-alt base6)

   (modeline-bg     '("#E8E8E8" nil nil))
   (modeline-bg-l   '("#EEEEEE" nil nil))
   (modeline-bg-inactive   '("#F5F5F5" nil nil))
   (modeline-bg-inactive-l '("#F0F0F0" nil nil)))


  ;;;; Base theme face overrides
  (((line-number &override) :foreground base5)
   ((line-number-current-line &override) :foreground base7)
   (mode-line
    :background modeline-bg :foreground modeline-fg
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color "#a5a5a5")))
   (mode-line-inactive
    :background modeline-bg-inactive :foreground modeline-fg-alt
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color "#a5a5a5")))
   (mode-line-emphasis :foreground violet)
   ((mode-line-highlight &override) :box '(:line-width 2 :color "#9599B0"))
   ((secondary-selection &override) :background warning-wash)
   (tooltip :background base0 :foreground fg)

   ;; Cursor — Espresso uses black on light
   (cursor :background "#000000")
   ;; Minibuffer prompt — use violet, not the yellow highlight colour
   (minibuffer-prompt :foreground violet)
   ;; Tooltip — Espresso style: light grey bg, dark fg
   (tooltip :background "#F5F5F5" :foreground fg)

   ;;;; Fix yellow-as-foreground leaks — #EEE00A is a search BG only
   (link                  :foreground teal :underline t :weight 'bold)
   (compilation-line-number :foreground violet)
   (xref-line-number      :foreground violet)
   (markdown-link-face    :foreground teal :underline t :weight 'normal)
   (org-list-dt           :foreground violet)
   (treemacs-tags-face    :foreground violet)
   (treemacs-fringe-indicator-face :foreground base6)
   (persp-face-lighter-default :foreground magenta)
   (evil-snipe-first-match-face :background highlight :foreground fg)
   (evil-snipe-matches-face :foreground violet)
   (evil-ex-search       :background highlight :foreground fg)
   (evil-ex-info         :foreground magenta)
   ;; Whitespace
   ((whitespace-space &override) :foreground "#CCCCCC")
   ;; Region / selection — Espresso cool grey
   ((region &override) :background selection)
   ;; hl-line — Espresso #AAAAAA40
   ((hl-line &override) :background base1)
   ;; Highlight — fix white text on amber
   ((highlight &override) :background highlight :foreground fg)
   ((isearch &override) :background highlight :foreground fg)
   ;; Pulse — Emacs uses bright yellow by default
   (pulse-highlight-start-face :background highlight :foreground fg)
   (pulse-highlight-face :background highlight :foreground fg)
   ;; minibuffer-nonselected — Emacs default is red-on-yellow, unreadable
   (minibuffer-nonselected :background base1 :foreground base6)

   ;;;; font-lock — the Espresso Tutti Colori palette
   (font-lock-comment-face             :foreground base6)
   (font-lock-comment-delimiter-face  :inherit 'font-lock-comment-face)
   (font-lock-constant-face           :foreground magenta
    :background (when doom-espresso-tinted-washes constant-wash))
   (font-lock-doc-face                :foreground teal
    :background (when doom-espresso-tinted-washes doc-wash))
   (font-lock-function-name-face      :foreground cyan)
   (font-lock-keyword-face            :foreground violet)
   (font-lock-builtin-face            :foreground blue)
   (font-lock-type-face               :foreground green)
   (font-lock-string-face             :foreground orange
    :background (when doom-espresso-tinted-washes string-wash))
   (font-lock-number-face             :foreground yellow)
   (font-lock-operator-face           :foreground fg-alt)
   (font-lock-property-name-face      :foreground cyan)
   (font-lock-property-use-face       :foreground fg-alt)
   (font-lock-variable-name-face      :foreground dark-green)
   (font-lock-variable-use-face       :foreground fg-alt)
   (font-lock-negation-char-face      :foreground red)
   (font-lock-preprocessor-face       :foreground base7)
   (font-lock-escape-face             :foreground orange)
   (font-lock-regexp-grouping-backslash :foreground orange)
   (font-lock-regexp-grouping-construct :foreground magenta)
   (font-lock-warning-face            :foreground red)

   ;;;; css-mode / scss-mode
   (css-proprietary-property :foreground magenta)
   (css-property             :foreground dark-green)
   (css-selector             :foreground dark-blue)

   ;;;; doom-modeline
   (doom-modeline-bar :background violet)
   (doom-modeline-urgent :foreground red)
   (doom-modeline-warning :foreground yellow)
   (doom-modeline-info :foreground blue)

   ;;;; Fix harsh magit diff heading (red bg + orange fg is unreadable)
   (magit-diff-lines-heading :background magenta :foreground bg)

   ;;;; elscreen
   (elscreen-tab-other-screen-face :background base2 :foreground base0)

   ;;;; markdown-mode
   (markdown-markup-face :foreground base5)
   (markdown-header-face :inherit 'bold :foreground violet)
   (markdown-url-face    :foreground teal :weight 'normal :underline t)
   (markdown-reference-face :foreground base6)
   (markdown-bold-face   :foreground red :weight 'bold)
   (markdown-italic-face :foreground magenta :slant 'italic)
   (markdown-list-face   :foreground base7)
   ((markdown-code-face &override) :background bg-alt)
   (markdown-highlighting-face :background highlight :foreground fg)

   ;;;; match-paren / show-paren
   (paren-face-match    :foreground fg :background base1 :weight 'ultra-bold)
   (paren-face-mismatch :foreground "#F9F2CE" :background red :weight 'ultra-bold)
   (paren-face-no-match :inherit 'paren-face-mismatch :weight 'ultra-bold)
   (show-paren-match    :background base1 :weight 'bold)
   (show-paren-mismatch :foreground "#F9F2CE" :background red :weight 'bold)

   ;;;; isearch — Espresso yellow highlight
   ((isearch &override) :background highlight :foreground fg)
   (lazy-highlight :background warning-wash :foreground fg)

   ;;;; outline <built-in>
   ((outline-1 &override) :foreground violet)
   ((outline-2 &override) :foreground cyan)
   ((outline-3 &override) :foreground green)
   ((outline-4 &override) :foreground (doom-darken violet 0.1))
   ((outline-5 &override) :foreground (doom-darken cyan 0.1))
   ((outline-6 &override) :foreground (doom-darken green 0.1))
   ((outline-7 &override) :foreground (doom-darken violet 0.2))
   ((outline-8 &override) :foreground (doom-darken cyan 0.2))

   ;;;; org <built-in>
   ((org-block &override) :background bg-alt)
   ((org-block-begin-line &override) :background bg-alt :foreground base6)
   (org-hide :foreground hidden)
   (org-link :foreground teal :underline t :weight 'bold)
   (org-todo :foreground red :weight 'bold)
   (org-done :foreground green :weight 'bold)

   ;;;; rainbow-delimiters — violet/purple family with green
   (rainbow-delimiters-depth-1-face :foreground violet)
   (rainbow-delimiters-depth-2-face :foreground cyan)
   (rainbow-delimiters-depth-3-face :foreground green)
   (rainbow-delimiters-depth-4-face :foreground blue)
   (rainbow-delimiters-depth-5-face :foreground magenta)
   (rainbow-delimiters-depth-6-face :foreground dark-green)
   (rainbow-delimiters-depth-7-face :foreground teal)
   (rainbow-delimiters-depth-8-face :foreground dark-blue)
   (rainbow-delimiters-depth-9-face :foreground dark-cyan)

   ;;;; solaire-mode — keep the same bg (Espresso doesn't dim)
   (solaire-default-face :background bg)
   (solaire-mode-line-face
    :inherit 'mode-line
    :background modeline-bg-l
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color "#a5a5a5")))
   (solaire-mode-line-inactive-face
    :inherit 'mode-line-inactive
    :background modeline-bg-inactive-l
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color "#a5a5a5"))))

  ;;;; Base theme variable overrides
  ())

;;; doom-espresso-theme.el ends here
