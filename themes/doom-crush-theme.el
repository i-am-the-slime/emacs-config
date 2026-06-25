;;; doom-crush-theme.el --- Challenger Deep structure, Charm Crush palette -*- lexical-binding: t; no-byte-compile: t; -*-
(require 'doom-themes)

(def-doom-theme doom-crush
  "Challenger Deep structure recolored with Charm's Crush (Charmtone Pantera) palette."

  ;; name        default   256       16
  ((bg         '("#201F26" "#1c1c1c" "black"        ))
   (bg-alt     '("#17161C" "#121212" "black"        ))
   (base0      '("#111016" "#080808" "black"        ))
   (base1      '("#2D2C36" "#262626" "brightblack"  ))  ; BBQ
   (base2      '("#3A3943" "#303030" "brightblack"  ))  ; Char
   (base3      '("#474651" "#444444" "brightblack"  ))
   (base4      '("#4D4C57" "#4e4e4e" "brightblack"  ))  ; Iron
   (base5      '("#605F6B" "#606060" "brightblack"  ))  ; Oyster
   (base6      '("#858392" "#808080" "brightblack"  ))  ; Squid
   (base7      '("#BFBCC8" "#bcbcbc" "brightwhite"  ))  ; Smoke
   (base8      '("#ECEBF0" "#eeeeee" "white"        ))  ; Sash
   (fg-alt     '("#BFBCC8" "#bcbcbc" "brightwhite"  ))  ; Smoke
   (fg         '("#ECEBF0" "#eeeeee" "white"        ))  ; Sash

   (grey       base4)
   (red        '("#FF577D" "#FF5577" "red"          ))  ; Coral
   (orange     '("#FF6DAA" "#FF66AA" "brightred"    ))  ; Tuna (bright red repurposed as orange)
   (green      '("#00FFB2" "#00FFBB" "green"        ))  ; Julep
   (teal       '("#4FBEFE" "#44BBFF" "brightgreen"  ))  ; Sardine
   (yellow     '("#E8FE96" "#EEFF99" "yellow"       ))  ; Zest
   (blue       '("#7272FF" "#7777FF" "brightblue"   ))  ; Guppy
   (dark-blue  '("#6B50FF" "#6655FF" "blue"         ))  ; Charple
   (magenta    '("#FF84FF" "#FF88FF" "magenta"      ))  ; Blush
   (violet     '("#FF60FF" "#FF66FF" "brightmagenta"))  ; Dolly
   (cyan       '("#00FFB2" "#00FFBB" "brightcyan"   ))  ; Julep
   (dark-cyan  '("#12C78F" "#11CC88" "cyan"         ))  ; Guac

   ;; face categories
   (highlight      violet)
   (vertical-bar   base1)
   (selection      dark-blue)
   (builtin        magenta)
   (comments       base5)
   (doc-comments   base6)
   (constants      cyan)
   (functions      magenta)
   (keywords       red)
   (methods        magenta)
   (operators      teal)
   (type           blue)
   (strings        yellow)
   (variables      yellow)
   (numbers        orange)
   (region         base2)
   (error          red)
   (warning        yellow)
   (success        green)
   (vc-modified    orange)
   (vc-added       green)
   (vc-deleted     red)

   (hidden              `(,(car bg) "black" "black"))
   (modeline-fg         'unspecified)
   (modeline-fg-alt     base5)
   (modeline-bg         `(,(doom-darken (car bg) 0.1) ,@(cdr base0)))
   (modeline-bg-l       `(,(doom-darken (car bg) 0.15) ,@(cdr base0)))
   (modeline-bg-inactive   `(,(car bg) ,@(cdr base1)))
   (modeline-bg-inactive-l (doom-darken bg 0.1)))

  ;;;; Base theme face overrides
  (((line-number &override) :foreground base4)
   ((line-number-current-line &override) :foreground fg)
   (mode-line
    :background modeline-bg :foreground modeline-fg)
   (mode-line-inactive
    :background modeline-bg-inactive :foreground modeline-fg-alt)
   (mode-line-emphasis :foreground highlight)
   ((secondary-selection &override) :background base0)
   (tooltip :background base0 :foreground fg)

   ;;;; css-mode / scss-mode
   (css-proprietary-property :foreground orange)
   (css-property             :foreground green)
   (css-selector             :foreground blue)
   ;;;; doom-modeline
   (doom-modeline-bar :background highlight)
   ;;;; markdown-mode
   (markdown-markup-face :foreground base5)
   (markdown-header-face :inherit 'bold :foreground red)
   ((markdown-code-face &override) :background base1)
   ;;;; outline / org
   ((outline-1 &override) :foreground blue :background 'unspecified)
   ((org-block &override) :background base1)
   ((org-block-begin-line &override) :background base1 :foreground comments)
   (org-hide :foreground hidden)
   (org-link :foreground teal :underline t :weight 'bold)
   ;;;; solaire-mode
   (solaire-mode-line-face :inherit 'mode-line :background modeline-bg-l)
   (solaire-mode-line-inactive-face :inherit 'mode-line-inactive :background modeline-bg-inactive-l)))

;;; doom-crush-theme.el ends here
