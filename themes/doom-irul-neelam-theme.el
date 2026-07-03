;;; doom-irul-neelam-theme.el --- Port of VSCode's Irul Theme - Neelam -*- lexical-binding: t; no-byte-compile: t; -*-
;;
;; Author: Mark Eibes
;; Source: https://github.com/shelcia/irul-theme (Irul Theme - Neelam)
;;
;;; Commentary:
;;  A dark theme ported from the VSCode "Irul Theme - Neelam" color scheme by
;;  Shelcia. Based on Halcyon, with a deep blue-black background and vivid
;;  syntax accents.
;;
;;; Code:

(require 'doom-themes)


;;
;;; Variables

(defgroup doom-irul-neelam-theme nil
  "Options for the `doom-irul-neelam' theme."
  :group 'doom-themes)

(defcustom doom-irul-neelam-padded-modeline doom-themes-padded-modeline
  "If non-nil, adds padding to the mode-line. Can be an integer to
determine the exact padding."
  :group 'doom-irul-neelam-theme
  :type '(choice integer boolean))


;;
;;; Theme definition

(def-doom-theme doom-irul-neelam
  "A dark theme ported from VSCode's Irul Theme - Neelam."

  ;; name        default   256       16
  ((bg         '("#091922" "#0c0c0c" "black"        ))
   (bg-alt     '("#091922" "#0c0c0c" "black"        ))  ; same as bg — solaire shouldn't tint
   (base0      '("#04101a" "#000000" "black"        ))
   (base1      '("#0d2431" "#1c1c1c" "brightblack"  ))  ; tab.active / list.activeSelection
   (base2      '("#0e3246" "#262626" "brightblack"  ))  ; list.inactiveSelection
   (base3      '("#16334a" "#303030" "brightblack"  ))
   (base4      '("#404040" "#3a3a3a" "brightblack"  ))  ; indent guide bg
   (base5      '("#585858" "#585858" "brightblack"  ))  ; tree indent guides
   (base6      '("#707070" "#707070" "brightblack"  ))  ; indent guide active
   (base7      '("#9a9a9a" "#9a9a9a" "brightblack"  ))  ; line numbers
   (base8      '("#dbdbdb" "#dbdbdb" "white"        ))
   (fg-alt     '("#cccccc" "#cccccc" "brightwhite"  ))
   (fg         '("#dbdbdb" "#dbdbdb" "white"        ))

   ;; Syntax accents from the VSCode theme
   (grey       base5)
   (red        '("#FF5862" "#FF5555" "red"           ))  ; invalid / deleted
   (orange     '("#FFA748" "#FFAA44" "brightred"     ))  ; changed / markup changed
   (green      '("#6cf080" "#66FF77" "green"         ))  ; git added / untracked
   (teal       '("#58FFE5" "#55FFEE" "brightgreen"   ))  ; types / classes
   (yellow     '("#e6c84a" "#e6c84a" "yellow"        ))  ; strings / headings
   (blue       '("#4da2ff" "#4d99ff" "brightblue"    ))  ; keywords / numbers / constants
   (light-blue '("#669BFF" "#6699FF" "blue"          ))  ; attributes
   (dark-blue  '("#264f78" "#265577" "blue"          ))  ; selection
   (magenta    '("#F563DF" "#FF66DD" "magenta"       ))  ; operators / decorators
   (violet     '("#c6fa19" "#ccff33" "brightmagenta" ))  ; imports / control keywords (lime)
   (cyan       '("#90D4FF" "#90D4FF" "brightcyan"    ))  ; functions
   (dark-cyan  '("#6CBDF0" "#6CBdf0" "cyan"          ))  ; block-level vars
   (dark-green '("#63f5b1" "#66ffaa" "green"         ))  ; language methods (this/self)

   ;; face categories -- required for all themes
   (highlight      blue)
   (vertical-bar   base0)
   (selection      dark-blue)
   (builtin        violet)
   (comments       '("#8695b7" "#8695b7" "brightblack"))
   (doc-comments   '("#9aabd0" "#9aabd0" "brightblack"))  ; lightened comment color
   (constants      blue)
   (functions      cyan)
   (keywords       blue)
   (methods        cyan)
   (operators      magenta)
   (type           teal)
   (strings        yellow)
   (variables      fg)
   (numbers        blue)
   (region         base2)
   (error          red)
   (warning        orange)
   (success        green)
   (vc-modified    dark-cyan)
   (vc-added       green)
   (vc-deleted     red)

   ;; custom categories
   (hidden     `(,(car bg) "black" "black"))
   (-modeline-pad
    (when doom-irul-neelam-padded-modeline
      (if (integerp doom-irul-neelam-padded-modeline)
          doom-irul-neelam-padded-modeline
        4)))

   (modeline-fg     'unspecified)
   (modeline-fg-alt base5)

   (modeline-bg
    `(,(doom-darken (car bg) 0.1) ,@(cdr base0)))
   (modeline-bg-l
    `(,(doom-darken (car bg) 0.15) ,@(cdr base0)))
   (modeline-bg-inactive   `(,(car bg) ,@(cdr base1)))
   (modeline-bg-inactive-l (doom-darken bg 0.1)))


  ;;;; Base theme face overrides
  (((line-number &override) :foreground base7)
   ((line-number-current-line &override) :foreground "#c6c6c6")
   (mode-line
    :background modeline-bg :foreground modeline-fg
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color ,modeline-bg)))
   (mode-line-inactive
    :background modeline-bg-inactive :foreground modeline-fg-alt
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color ,modeline-bg-inactive)))
   (mode-line-emphasis :foreground highlight)
   ((mode-line-highlight &override) :background cyan)
   ((secondary-selection &override) :background base0)
   (tooltip :background base0 :foreground fg)

   ;; Cursor — VSCode uses #e6e6e6
   (cursor :background "#e6e6e6")
   ;; Whitespace — VSCode #e3e4e229
   ((whitespace-space &override) :foreground "#3a4a5a")
   ;; Region / selection — VSCode #264f78
   ((region &override) :background dark-blue)

   ;;;; font-lock refinements to match VSCode token scopes
   (font-lock-comment-face             :foreground comments :slant 'italic)
   (font-lock-comment-delimiter-face  :inherit 'font-lock-comment-face)
   (font-lock-constant-face           :foreground blue)
   (font-lock-function-name-face      :foreground cyan)
   (font-lock-function-call-face      :inherit 'font-lock-function-name-face :slant 'italic :foreground (doom-blend cyan fg 0.7))
   (font-lock-keyword-face            :foreground blue)
   (font-lock-builtin-face           :foreground violet)
   (font-lock-type-face               :foreground teal)
   (font-lock-string-face             :foreground yellow)
   (font-lock-number-face             :foreground blue)
   (font-lock-operator-face           :foreground magenta)
   (font-lock-property-name-face      :foreground cyan)
   (font-lock-property-use-face       :foreground fg)
   (font-lock-variable-name-face      :foreground fg)
   (font-lock-variable-use-face       :foreground fg)
   (font-lock-negation-char-face      :foreground magenta)
   (font-lock-escape-face             :foreground yellow)
   (font-lock-regexp-grouping-backslash :foreground yellow)
   (font-lock-regexp-grouping-construct :foreground yellow)
   ;;;; css-mode / scss-mode
   (css-proprietary-property :foreground magenta)
   (css-property             :foreground magenta)
   (css-selector             :foreground light-blue)

   ;;;; doom-modeline
   (doom-modeline-bar :background highlight)
   (doom-modeline-urgent :foreground red)
   (doom-modeline-warning :foreground orange)
   (doom-modeline-info :foreground blue)

   ;;;; elscreen
   (elscreen-tab-other-screen-face :background base2 :foreground base0)

   ;;;; markdown-mode
   (markdown-markup-face :foreground base5)
   (markdown-header-face :inherit 'bold :foreground yellow)
   (markdown-url-face    :foreground dark-cyan :weight 'normal :underline t)
   (markdown-reference-face :foreground base6)
   (markdown-bold-face   :foreground red :weight 'bold)
   (markdown-italic-face :foreground green :slant 'italic)
   (markdown-list-face   :foreground fg)
   ((markdown-code-face &override) :background base1)

   ;;;; match-paren / show-paren
   (paren-face-match    :foreground teal   :background base0 :weight 'ultra-bold)
   (paren-face-mismatch :foreground red    :background violet :weight 'ultra-bold)
   (paren-face-no-match :inherit 'paren-face-mismatch :weight 'ultra-bold)
   (show-paren-match    :foreground teal   :weight 'ultra-bold)
   (show-paren-mismatch :foreground red    :weight 'ultra-bold)

   ;;;; outline <built-in>
   ((outline-1 &override) :foreground yellow)
   ((outline-2 &override) :foreground cyan)
   ((outline-3 &override) :foreground teal)
   ((outline-4 &override) :foreground (doom-darken blue 0.1))
   ((outline-5 &override) :foreground (doom-darken yellow 0.1))
   ((outline-6 &override) :foreground (doom-darken cyan 0.1))
   ((outline-7 &override) :foreground (doom-darken blue 0.2))
   ((outline-8 &override) :foreground (doom-darken yellow 0.2))

   ;;;; org <built-in>
   ((org-block &override) :background base1)
   ((org-block-begin-line &override) :background base1 :foreground comments)
   (org-hide :foreground hidden)
   (org-link :foreground dark-cyan :underline t :weight 'bold)
   (org-todo :foreground red :weight 'bold)
   (org-done :foreground green :weight 'bold)

   ;;;; rainbow-delimiters — cycle through the theme palette
   (rainbow-delimiters-depth-1-face :foreground cyan)
   (rainbow-delimiters-depth-2-face :foreground yellow)
   (rainbow-delimiters-depth-3-face :foreground teal)
   (rainbow-delimiters-depth-4-face :foreground magenta)
   (rainbow-delimiters-depth-5-face :foreground blue)
   (rainbow-delimiters-depth-6-face :foreground green)
   (rainbow-delimiters-depth-7-face :foreground orange)
   (rainbow-delimiters-depth-8-face :foreground light-blue)
   (rainbow-delimiters-depth-9-face :foreground violet)

   ;;;; solaire-mode
   (solaire-mode-line-face
    :inherit 'mode-line
    :background modeline-bg-l
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color ,modeline-bg-l)))
   (solaire-mode-line-inactive-face
    :inherit 'mode-line-inactive
    :background modeline-bg-inactive-l
    :box (if -modeline-pad `(:line-width ,-modeline-pad :color ,modeline-bg-inactive-l))))

  ;;;; Base theme variable overrides
  ())

;;; doom-irul-neelam-theme.el ends here
