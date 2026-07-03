;;; -*- lexical-binding: t; -*-
;;; Persistent test-runner panel for graph-runner (IntelliJ-style).
;;;   SPC m l  open the test panel (shows all project tests)
;;;
;;; In *gr-tests* (keys also shown in the footer line at the bottom):
;;;   r / RET  run test at point        t  run all not-run / failed
;;;   f        re-run only failed      a  add tests via fuzzy picker
;;;   g        refresh from project     c  clear all results
;;;   o        show last test output    ?  show keybinding help
;;;   q        quit
;;;
;;; Status column: · not-run / spinner running / ✓ pass / ✗ fail.
;;; Colors track the active Doom theme via `doom-color'.
;;; Keys are bound in BOTH the plain keymap and evil's normal-state local
;;; map so they work under evil (which would otherwise shadow `r`, `t`,
;;; `f`, `c`, etc. with its own operators).

(require 'subr-x)
(require 'compile)
(require 'cl-lib)

;;; --- theme colors -----------------------------------------------------
;; Resolved lazily from the active Doom theme so the panel matches the
;; rest of the UI. Falls back to sensible defaults if doom-themes is
;; unavailable (e.g. `emacs -Q`).

(defun my/gr--color (name)
  "Return Doom theme color NAME, or nil."
  (and (fboundp 'doom-color) (doom-color name)))

(defvar my/gr--icon-cache (make-hash-table :test 'equal)
  "Cache of built SVG images keyed by (STATUS . ROTATION).
Cleared by `my/gr--apply-theme-faces' on theme change.")

(defun my/gr--apply-theme-faces ()
  "Refresh the panel faces from the active Doom theme."
  (let ((green   (or (my/gr--color 'green)   "#50fa7b"))
        (red     (or (my/gr--color 'red)     "#ff5555"))
        (yellow  (or (my/gr--color 'yellow)  "#f1fa8c"))
        (magenta (or (my/gr--color 'violet)  "#bd93f9"))
        (base5   (or (my/gr--color 'base5)   "#6272a4")))
    (set-face-attribute 'my/gr-test-pass    nil :foreground green  :weight 'bold)
    (set-face-attribute 'my/gr-test-fail    nil :foreground red    :weight 'bold)
    (set-face-attribute 'my/gr-test-running nil :foreground yellow :weight 'bold)
    (set-face-attribute 'my/gr-test-idle    nil :foreground base5)
    (set-face-attribute 'my/gr-test-waiting nil :foreground (or (my/gr--color 'cyan) "#8be9fd"))
    (set-face-attribute 'my/gr-test-header  nil :foreground magenta :weight 'bold)
    (set-face-attribute 'my/gr-test-footer-key   nil :foreground magenta :weight 'bold)
    (set-face-attribute 'my/gr-test-footer-desc nil :foreground base5)
    (set-face-attribute 'my/gr-test-footer-sep  nil :foreground (or (my/gr--color 'base3) "#44475a")))
  ;; SVG icon colors track the faces, so bust the cache on theme change.
  (clrhash my/gr--icon-cache))

(add-hook 'my/gr-test-list-mode-hook #'my/gr--apply-theme-faces)
;; Re-apply when the theme changes (e.g. `load-theme`).
(with-eval-after-load 'doom-themes
  (add-hook 'window-configuration-change-hook #'my/gr--apply-theme-faces))

;;; --- state ------------------------------------------------------------

(defvar my/gr-tests nil
  "List of plists: (:name :pkg :file :line :status).
`status' is one of not-run, running, pass, fail.")
(make-variable-buffer-local 'my/gr-tests)

(defvar my/gr-test-timer nil
  "Animation timer for the spinner in the *gr-tests* buffer.")
(make-variable-buffer-local 'my/gr-test-timer)

;; The spinner is one SVG (radix "reload" icon) rotated by these angles
;; across frames via Emacs's `:rotation' image property.
(defconst my/gr-spinner-angles [0 90 180 270]
  "Rotation degrees for each spinner frame.")
(defvar my/gr-spinner-index 0)

(defconst my/gr-status-col-width 3
  "Width of the Status column in the test panel.")

;;; --- SVG icons -------------------------------------------------------
;; Radix-ui style 15x15 icons. `currentColor' is substituted with the
;; hex color resolved from the matching face so icons track the active
;; Doom theme. Images are cached per (status . rotation) and the cache
;; is busted in `my/gr--apply-theme-faces' on theme change.

(defconst my/gr-svg-check
  "<path d=\"M7.49991 0.877045C3.84222 0.877045 0.877075 3.84219 0.877075 7.49988C0.877075 11.1575 3.84222 14.1227 7.49991 14.1227C11.1576 14.1227 14.1227 11.1575 14.1227 7.49988C14.1227 3.84219 11.1576 0.877045 7.49991 0.877045ZM1.82708 7.49988C1.82708 4.36686 4.36689 1.82704 7.49991 1.82704C10.6329 1.82704 13.1727 4.36686 13.1727 7.49988C13.1727 10.6329 10.6329 13.1727 7.49991 13.1727C4.36689 13.1727 1.82708 10.6329 1.82708 7.49988ZM10.1589 5.53774C10.3178 5.31191 10.2636 5.00001 10.0378 4.84109C9.81194 4.68217 9.50004 4.73642 9.34112 4.96225L6.51977 8.97154L5.35681 7.78706C5.16334 7.59002 4.84677 7.58711 4.64973 7.78058C4.45268 7.97404 4.44978 8.29061 4.64325 8.48765L6.22658 10.1003C6.33054 10.2062 6.47617 10.2604 6.62407 10.2483C6.77197 10.2363 6.90686 10.1591 6.99226 10.0377L10.1589 5.53774Z\" fill=\"currentColor\" fill-rule=\"evenodd\" clip-rule=\"evenodd\"></path>"
  "SVG body for the pass (check-circled) icon.")

(defconst my/gr-svg-cross
  "<path d=\"M0.877075 7.49988C0.877075 3.84219 3.84222 0.877045 7.49991 0.877045C11.1576 0.877045 14.1227 3.84219 14.1227 7.49988C14.1227 11.1575 11.1576 14.1227 7.49991 14.1227C3.84222 14.1227 0.877075 11.1575 0.877075 7.49988ZM7.49991 1.82704C4.36689 1.82704 1.82708 4.36686 1.82708 7.49988C1.82708 10.6329 4.36689 13.1727 7.49991 13.1727C10.6329 13.1727 13.1727 10.6329 13.1727 7.49988C13.1727 4.36686 10.6329 1.82704 7.49991 1.82704ZM9.85358 5.14644C10.0488 5.3417 10.0488 5.65829 9.85358 5.85355L8.20713 7.49999L9.85358 9.14644C10.0488 9.3417 10.0488 9.65829 9.85358 9.85355C9.65832 10.0488 9.34173 10.0488 9.14647 9.85355L7.50002 8.2071L5.85358 9.85355C5.65832 10.0488 5.34173 10.0488 5.14647 9.85355C4.95121 9.65829 4.95121 9.3417 5.14647 9.14644L6.79292 7.49999L5.14647 5.85355C4.95121 5.65829 4.95121 5.3417 5.14647 5.14644C5.34173 4.95118 5.65832 4.95118 5.85358 5.14644L7.50002 6.79289L9.14647 5.14644C9.34173 4.95118 9.65832 4.95118 9.85358 5.14644Z\" fill=\"currentColor\" fill-rule=\"evenodd\" clip-rule=\"evenodd\"></path>"
  "SVG body for the fail (cross-circled) icon.")

(defconst my/gr-svg-reload
  "<path d=\"M1.90321 7.29677C1.90321 10.341 4.11041 12.4147 6.58893 12.8439C6.87255 12.893 7.06266 13.1627 7.01355 13.4464C6.96444 13.73 6.69471 13.9201 6.41109 13.871C3.49942 13.3668 0.86084 10.9127 0.86084 7.29677C0.860839 5.76009 1.55996 4.55245 2.37639 3.63377C2.96124 2.97568 3.63034 2.44135 4.16846 2.03202L2.53205 2.03202C2.25591 2.03202 2.03205 1.80816 2.03205 1.53202C2.03205 1.25588 2.25591 1.03202 2.53205 1.03202L5.53205 1.03202C5.80819 1.03202 6.03205 1.25588 6.03205 1.53202L6.03205 4.53202C6.03205 4.80816 5.80819 5.03202 5.53205 5.03202C5.25591 5.03202 5.03205 4.80816 5.03205 4.53202L5.03205 2.68645L5.03054 2.68759L5.03045 2.68766L5.03044 2.68767L5.03043 2.68767C4.45896 3.11868 3.76059 3.64538 3.15554 4.3262C2.44102 5.13021 1.90321 6.10154 1.90321 7.29677ZM13.0109 7.70321C13.0109 4.69115 10.8505 2.6296 8.40384 2.17029C8.12093 2.11718 7.93465 1.84479 7.98776 1.56188C8.04087 1.27898 8.31326 1.0927 8.59616 1.14581C11.4704 1.68541 14.0532 4.12605 14.0532 7.70321C14.0532 9.23988 13.3541 10.4475 12.5377 11.3662C11.9528 12.0243 11.2837 12.5586 10.7456 12.968L12.3821 12.968C12.6582 12.968 12.8821 13.1918 12.8821 13.468C12.8821 13.7441 12.6582 13.968 12.3821 13.968L9.38205 13.968C9.10591 13.968 8.88205 13.7441 8.88205 13.468L8.88205 10.468C8.88205 10.1918 9.10591 9.96796 9.38205 9.96796C9.65819 9.96796 9.88205 10.1918 9.88205 10.468L9.88205 12.3135L9.88362 12.3123C10.4551 11.8813 11.1535 11.3546 11.7585 10.6738C12.4731 9.86976 13.0109 8.89844 13.0109 7.70321Z\" fill=\"currentColor\" fill-rule=\"evenodd\" clip-rule=\"evenodd\"></path>"
  "SVG body for the running (reload) icon; rotated per frame.")

(defconst my/gr-svg-circle
  "<circle cx=\"7.5\" cy=\"7.5\" r=\"6.1\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.1\"/>"
  "SVG body for the idle (empty circle) icon.")

(defconst my/gr-svg-clock
  "<path d=\"M7.5 0.875C3.84222 0.875 0.875 3.84222 0.875 7.5C0.875 11.1578 3.84222 14.125 7.5 14.125C11.1578 14.125 14.125 11.1578 14.125 7.5C14.125 3.84222 11.1578 0.875 7.5 0.875ZM1.825 7.5C1.825 4.36686 4.36686 1.825 7.5 1.825C10.6331 1.825 13.175 4.36686 13.175 7.5C13.175 10.6331 10.6331 13.175 7.5 13.175C4.36686 13.175 1.825 10.6331 1.825 7.5ZM7.5 3.125C7.77614 3.125 8 3.34886 8 3.625V7.5L10.5 9C10.7265 9.14367 10.7937 9.44853 10.65 9.675C10.5063 9.90147 10.2015 9.96867 9.975 9.825L7.2375 8.05C7.0875 7.95 7 7.78 7 7.6V3.625C7 3.34886 7.22386 3.125 7.5 3.125Z\" fill=\"currentColor\" fill-rule=\"evenodd\" clip-rule=\"evenodd\"></path>"
  "SVG body for the waiting (clock-circled) icon.")

(defun my/gr--face-foreground (face)
  "Return the hex foreground of FACE, or a default."
  (let ((c (face-attribute face :foreground nil 'default)))
    (if (or (null c) (eq c 'unspecified)) "#6272a4" c)))

(defun my/gr--status-body (status)
  "Return the SVG body string for STATUS."
  (pcase status
    ('pass    my/gr-svg-check)
    ('fail    my/gr-svg-cross)
    ('running my/gr-svg-reload)
    ('waiting my/gr-svg-clock)
    (_        my/gr-svg-circle)))

(defun my/gr--status-face (status)
  "Return the face whose foreground colors the STATUS icon."
  (pcase status
    ('pass    'my/gr-test-pass)
    ('fail    'my/gr-test-fail)
    ('running 'my/gr-test-running)
    ('waiting 'my/gr-test-waiting)
    (_        'my/gr-test-idle)))

(defun my/gr--build-icon (status &optional rotation)
  "Build (or fetch from cache) an SVG image for STATUS at ROTATION degrees."
  (let ((key (cons status (or rotation 0))))
    (or (gethash key my/gr--icon-cache)
        (let* ((color (my/gr--face-foreground (my/gr--status-face status)))
               (body (my/gr--status-body status))
               (filled (replace-regexp-in-string "currentColor" color body))
               (svg (format "<svg width=\"15\" height=\"15\" viewBox=\"0 0 15 15\" fill=\"none\" xmlns=\"http://www.w3.org/2000/svg\">%s</svg>" filled))
               (img (create-image svg 'svg t :ascent 'center
                                  :rotation (or rotation 0))))
          (puthash key img my/gr--icon-cache)
          img))))

(defun my/gr--icon-display-p ()
  "Return non-nil if image display is available (GUI)."
  (and (fboundp 'display-images-p) (display-images-p)))

(defun my/gr--status-icon (status)
  "Return a propertized string showing the icon for STATUS.
For `running' the icon is rotated by the current spinner frame angle.
Falls back to text glyphs when image display is unavailable."
  (if (my/gr--icon-display-p)
      (let* ((rotation (when (eq status 'running)
                         (aref my/gr-spinner-angles my/gr-spinner-index)))
             (img (my/gr--build-icon status rotation)))
        (propertize " " 'display img 'rear-nonsticky t))
    (pcase status
      ('pass    (propertize "✓" 'face 'my/gr-test-pass))
      ('fail    (propertize "✗" 'face 'my/gr-test-fail))
      ('running (propertize (aref (vector "◐" "◓" "◑" "◒") my/gr-spinner-index)
                            'face 'my/gr-test-running))
      ('waiting (propertize "◷" 'face 'my/gr-test-waiting))
      (_        (propertize "·" 'face 'my/gr-test-idle)))))

;;; --- faces ------------------------------------------------------------

;; Defaults are Dracula-ish; `my/gr--apply-theme-faces' overrides them
;; with the active Doom theme's palette at mode-init time.
(defface my/gr-test-pass
  '((t :foreground "#50fa7b" :weight bold))
  "Face for passing tests."
  :group 'graph-runner)

(defface my/gr-test-fail
  '((t :foreground "#ff5555" :weight bold))
  "Face for failing tests."
  :group 'graph-runner)

(defface my/gr-test-running
  '((t :foreground "#f1fa8c" :weight bold))
  "Face for running tests."
  :group 'graph-runner)

(defface my/gr-test-idle
  '((t :foreground "#6272a4"))
  "Face for not-yet-run tests."
  :group 'graph-runner)

(defface my/gr-test-waiting
  '((t :foreground "#8be9fd"))
  "Face for queued (waiting) tests."
  :group 'graph-runner)

(defface my/gr-test-header
  '((t :foreground "#bd93f9" :weight bold))
  "Face for the panel header line."
  :group 'graph-runner)

(defface my/gr-test-footer-key
  '((t :foreground "#bd93f9" :weight bold))
  "Face for keys in the footer line."
  :group 'graph-runner)

(defface my/gr-test-footer-desc
  '((t :foreground "#6272a4"))
  "Face for descriptions in the footer line."
  :group 'graph-runner)

(defface my/gr-test-footer-sep
  '((t :foreground "#44475a"))
  "Face for separators in the footer line."
  :group 'graph-runner)

;;; --- scanning ---------------------------------------------------------

(defun my/gr--scan-project-tests (&optional force)
  "Scan graph-runner for all Test functions.  Cached; FORCE to rescan."
  (let ((root (expand-file-name "~/code/graph-runner")))
    (if (and my/gr-tests (not force)) my/gr-tests
      (let (tests)
        (let ((default-directory root)
              (non-essential t))
          (dolist (f (split-string
                      (shell-command-to-string "git ls-files '*_test.go'")
                      "\n" t))
            (with-temp-buffer
              (insert-file-contents f)
              (goto-char (point-min))
              (while (re-search-forward
                      "^func[[:space:]]+\\(Test[[:alnum:]_]+\\)" nil t)
                (push (list :name (match-string 1)
                            :pkg (file-name-directory (expand-file-name f root))
                            :file f
                            :line (line-number-at-pos (match-beginning 0))
                            :status 'not-run)
                      tests)))))
        (setq my/gr-tests (nreverse tests))))))

(defun my/gr--short-pkg (dir)
  "Trim DIR to the package path under graph-runner."
  (let ((root (expand-file-name "~/code/graph-runner/")))
    (if (string-prefix-p root dir)
        (substring dir (length root))
      dir)))

;;; --- rendering --------------------------------------------------------

(defun my/gr--render ()
  "Full reprint of the tests buffer."
  (setq tabulated-list-entries
        (mapcar
         (lambda (t_)
           (let* ((name (plist-get t_ :name))
                  (pkg (my/gr--short-pkg (plist-get t_ :pkg)))
                  (status (plist-get t_ :status))
                  (icon  (my/gr--status-icon status))
                  (name-face (pcase status
                               ('pass 'my/gr-test-pass)
                               ('fail 'my/gr-test-fail)
                               ('running 'my/gr-test-running)
                               (_ 'default))))
             (list t_
                   (vector icon
                           (propertize name 'face name-face)
                           (propertize pkg 'face 'shadow)))))
         my/gr-tests))
  (tabulated-list-init-header)
  (let* ((win (get-buffer-window (current-buffer)))
         (old-point (point))
         (old-start (and win (window-start win))))
    (save-excursion
      (let ((inhibit-read-only t))
        (erase-buffer)
        (tabulated-list-print t)))
    ;; restore cursor + scroll so a run doesn't throw the view to the top
    (when win
      (with-selected-window win
        (goto-char old-point)
        (when old-start
          (set-window-start win old-start t))))))

(defun my/gr--update-running-rows ()
  "Refresh the status cell of each running row, in place.
Flicker-free: no erase, no cursor jump.  In GUI builds the cell is a
single image char whose `display' property is swapped for the next
rotation; in a terminal it rewrites the glyph text."
  (let ((inhibit-read-only t))
    (save-excursion
      (goto-char (point-min))
      (let (id)
        (while (setq id (get-text-property (point) 'tabulated-list-id))
          (when (eq (plist-get id :status) 'running)
            (let* ((bol (line-beginning-position))
                   (pos (+ bol tabulated-list-padding))
                   (cell (my/gr--status-icon 'running)))
              (if (my/gr--icon-display-p)
                  ;; image cell: replace the `display' property on the
                  ;; single status char.
                  (put-text-property pos (1+ pos) 'display
                                     (get-text-property 0 'display cell))
                ;; text fallback cell: rewrite the width-N status text.
                (let* ((w my/gr-status-col-width)
                       (end (min (point-max) (+ pos w)))
                       (pad (make-string (max 0 (- w 1)) ?\s)))
                  (delete-region pos end)
                  (goto-char pos)
                  (insert cell pad)))))
          (forward-line 1))))))

(defun my/gr--tick ()
  "Advance the spinner one frame and update running rows + header.
Lightweight: no full reprint, so no flicker or cursor jump."
  (when (buffer-live-p (get-buffer "*gr-tests*"))
    (with-current-buffer "*gr-tests*"
      (condition-case nil
          (progn
            (setq my/gr-spinner-index
                  (mod (1+ my/gr-spinner-index)
                       (length my/gr-spinner-angles)))
            (if (zerop (my/gr--running-count))
                (my/gr--stop-spinner)
              (my/gr--update-running-rows)
              ;; header-line-format is `:eval', so this repaints it.
              (force-mode-line-update)))
        (error (my/gr--stop-spinner))))))

(defun my/gr--running-count ()
  "Number of tests currently running."
  (cl-count-if (lambda (t_) (eq (plist-get t_ :status) 'running))
               my/gr-tests))

(defun my/gr--start-spinner ()
  "Start the spinner animation timer."
  (when my/gr-test-timer (cancel-timer my/gr-test-timer))
  (setq my/gr-spinner-index 0)
  (setq my/gr-test-timer
        (run-with-timer 0 0.06 #'my/gr--tick)))

(defun my/gr--stop-spinner ()
  "Stop the spinner animation timer."
  (when my/gr-test-timer
    (cancel-timer my/gr-test-timer)
    (setq my/gr-test-timer nil)))

;;; --- running ---------------------------------------------------------

(defun my/gr--parse-output (output)
  "Parse `go test -v' OUTPUT.  Return alist (TEST-NAME . STATUS)."
  (let (result)
    (with-temp-buffer
      (insert output)
      (goto-char (point-min))
      (while (re-search-forward
              "^--- \\(PASS\\|FAIL\\|SKIP\\): \\(Test[[:alnum:]_]+\\)" nil t)
        (let ((status (intern (downcase (match-string 1))))
              (name (match-string 2)))
          (let ((existing (assoc name result #'string=)))
            (if existing
                (setcdr existing status)
              (push (cons name status) result)))))
      ;; a non-zero exit with no --- PASS/FAIL lines means the package
      ;; failed to build / panicked; mark everything as fail.
      (goto-char (point-min))
      (when (re-search-forward "^FAIL\\b" nil t)
        (dolist (cell result)
          (unless (memq (cdr cell) '(pass skip))
            (setcdr cell 'fail)))))
    result))

(defun my/gr--run (tests)
  "Run TESTS (list of plists) and update their status.
Packages are run one at a time (sequential) so you can watch each row
flip to running then pass/fail, and the machine isn't hammered by many
concurrent `go test' processes."
  (when (null tests)
    (user-error "No tests to run"))
  ;; mark all as waiting (queued); each package flips to running in turn
  (dolist (t_ tests)
    (plist-put t_ :status 'waiting))
  (my/gr--render)
  ;; group by package: ((dir . (test1 test2 ...)) ...)
  (let ((by-pkg nil)
        (remaining 0))
    (dolist (t_ tests)
      (let ((dir (plist-get t_ :pkg)))
        (setf (alist-get dir by-pkg nil nil #'equal)
              (append (alist-get dir by-pkg nil nil #'equal) (list t_)))))
    (setq remaining (length by-pkg))
    ;; Build a queue and run it sequentially: each sentinel pops the
    ;; next package and starts its process.  This keeps only one `go
    ;; test' alive at a time.
    (let ((queue (mapcar #'copy-sequence by-pkg)))
      (my/gr--run-next-pkg queue remaining))))

(defun my/gr--run-next-pkg (queue remaining)
  "Pop the next package off QUEUE and run its tests.
REMAINING is the shared countdown (decf'd per package as it finishes).
When QUEUE is empty, stop the spinner and re-render."
  (if (null queue)
      (when (buffer-live-p (get-buffer "*gr-tests*"))
        (with-current-buffer "*gr-tests*"
          (my/gr--stop-spinner)
          (my/gr--render)))
    (let* ((entry (pop queue))
           (dir (car entry))
           (pkg-tests (cdr entry))
           (names (mapcar (lambda (t_) (plist-get t_ :name)) pkg-tests))
           (pattern (mapconcat #'identity names "|"))
           (cmd (list "go" "test" "-v"
                      (format "-run=^(%s)$" pattern) "./"))
           (proc-name (format "gr-test-%s" dir))
           (buf (generate-new-buffer " *gr-test-proc*"))
           (output ""))
      ;; flip this package's tests from waiting -> running
      (dolist (t_ pkg-tests)
        (plist-put t_ :status 'running))
      (my/gr--start-spinner)
      (when (buffer-live-p (get-buffer "*gr-tests*"))
        (with-current-buffer "*gr-tests*" (my/gr--render)))
      (let ((default-directory dir))
        (make-process
         :name proc-name
         :buffer buf
         :command cmd
         :connection-type 'pipe
         :filter
         (lambda (_proc chunk)
           (setq output (concat output chunk)))
         :sentinel
         (lambda (_proc _event)
           (condition-case nil
               (progn
                 (let ((results (my/gr--parse-output output)))
                   (dolist (t_ pkg-tests)
                     (let* ((name (plist-get t_ :name))
                            (cell (assoc name results #'string=))
                            (r (cdr cell)))
                       (plist-put t_ :status (or r 'fail)))))
                 (when (buffer-live-p (get-buffer "*gr-tests*"))
                   (with-current-buffer "*gr-tests*"
                     (cl-decf remaining)
                     (my/gr--render)))
                 (when (buffer-live-p buf)
                   (kill-buffer buf))
                 ;; chain to the next package in the queue
                 (my/gr--run-next-pkg queue remaining))
             (error nil))))))))

;;; --- commands --------------------------------------------------------

(defun my/gr-test-list ()
  "Open the persistent test panel for graph-runner."
  (interactive)
  (let ((buf (get-buffer-create "*gr-tests*")))
    (with-current-buffer buf
      (my/gr-test-list-mode)
      (when (null my/gr-tests)
        (setq my/gr-tests (my/gr--scan-project-tests t)))
      (my/gr--render))
    (switch-to-buffer buf))
  (message "Test panel ready — press ? for keys, r to run the test at point"))

(defun my/gr-test-run-at-point ()
  "Run the test at point."
  (interactive)
  (let ((t_ (tabulated-list-get-id)))
    (unless t_ (user-error "No test here — move the cursor onto a test row"))
    (my/gr--run (list t_))))

(defun my/gr-test-run-all ()
  "Run all not-run / failed / waiting tests currently in the list."
  (interactive)
  (let ((to-run (cl-remove-if-not
                 (lambda (t_) (memq (plist-get t_ :status) '(not-run fail waiting)))
                 my/gr-tests)))
    (if to-run
        (my/gr--run to-run)
      (message "Nothing to run — all tests already passed (press c to clear)"))))

(defun my/gr-test-run-failed ()
  "Re-run only failed tests."
  (interactive)
  (let ((failed (cl-remove-if-not
                 (lambda (t_) (eq (plist-get t_ :status) 'fail))
                 my/gr-tests)))
    (if failed
        (my/gr--run failed)
      (message "No failed tests"))))

(defun my/gr-test-refresh ()
  "Re-scan the project for tests, preserving known statuses."
  (interactive)
  (message "Scanning project for tests...")
  (let ((new (my/gr--scan-project-tests t))
        (old (copy-sequence my/gr-tests)))
    (dolist (t_ new)
      (let ((old-entry (cl-find (plist-get t_ :name) old :key (lambda (x) (plist-get x :name)))))
        (when old-entry
          (plist-put t_ :status (plist-get old-entry :status)))))
    (setq my/gr-tests new)
    (my/gr--render)
    (message "Found %d tests" (length new))))

(defun my/gr-test-clear ()
  "Clear all results (set everything to not-run)."
  (interactive)
  (my/gr--stop-spinner)
  (dolist (t_ my/gr-tests)
    (plist-put t_ :status 'not-run))
  (my/gr--render)
  (message "Cleared all results"))

(defun my/gr-test-add ()
  "Add tests to the list via fuzzy picker."
  (interactive)
  (let* ((names (mapcar (lambda (t_) (plist-get t_ :name)) my/gr-tests))
         (selected (completing-read-multiple "Mark tests: " names nil t)))
    (dolist (n selected)
      (let ((t_ (cl-find n my/gr-tests :key (lambda (x) (plist-get x :name)) :test #'string=)))
        (when t_ (plist-put t_ :status 'not-run))))
    (my/gr--render)))

(defun my/gr-test-jump ()
  "Jump to the test at point."
  (interactive)
  (let* ((t_ (tabulated-list-get-id))
         (name (and t_ (plist-get t_ :name)))
         (file (and t_ (plist-get t_ :file)))
         (line (and t_ (plist-get t_ :line))))
    (unless name (user-error "No test here"))
    (let ((full (expand-file-name file (expand-file-name "~/code/graph-runner"))))
      (if (file-exists-p full)
          (progn
            (find-file full)
            (goto-char (point-min))
            (forward-line (1- line)))
        (message "File not found: %s" full)))))

(defun my/gr-test-show-output ()
  "Show the raw `go test -v' output buffer for the last run, if any."
  (interactive)
  (let ((buf (cl-find-if (lambda (b) (string-match-p "gr-test-proc" (buffer-name b)))
                         (buffer-list))))
    (if buf
        (pop-to-buffer buf)
      (message "No test output buffer (it gets cleaned up after success)"))))

;;; --- help ------------------------------------------------------------

(defconst my/gr-test-help-text
  (concat
   (propertize "graph-runner test panel — keys\n\n" 'face 'my/gr-test-header)
   (propertize "  r / RET" 'face 'my/gr-test-header) "  run test at point\n"
   (propertize "  t        " 'face 'my/gr-test-header) "  run all not-run / failed\n"
   (propertize "  f        " 'face 'my/gr-test-header) "  re-run only failed tests\n"
   (propertize "  a        " 'face 'my/gr-test-header) "  fuzzy-pick tests to mark\n"
   (propertize "  g        " 'face 'my/gr-test-header) "  refresh scan (pick up new tests)\n"
   (propertize "  c        " 'face 'my/gr-test-header) "  clear all results to not-run\n"
   (propertize "  RET      " 'face 'my/gr-test-header) "  jump to test definition\n"
   (propertize "  o        " 'face 'my/gr-test-header) "  show last test output\n"
   (propertize "  ?        " 'face 'my/gr-test-header) "  show this help\n"
   (propertize "  q        " 'face 'my/gr-test-header) "  quit\n\n"
   "Status:  · not-run   ◐ running   ✓ pass   ✗ fail"))

(defun my/gr-test-help ()
  "Show the keybinding guide for the test panel."
  (interactive)
  (let ((buf (get-buffer-create "*gr-tests-help*")))
    (with-current-buffer buf
      (setq buffer-read-only nil)
      (erase-buffer)
      (insert my/gr-test-help-text)
      (goto-char (point-min))
      (view-mode 1))
    (switch-to-buffer buf)))

;;; --- mode ------------------------------------------------------------

(defvar my/gr-test-list-mode-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "r") #'my/gr-test-run-at-point)
    (define-key m (kbd "t") #'my/gr-test-run-all)
    (define-key m (kbd "f") #'my/gr-test-run-failed)
    (define-key m (kbd "a") #'my/gr-test-add)
    (define-key m (kbd "g") #'my/gr-test-refresh)
    (define-key m (kbd "c") #'my/gr-test-clear)
    (define-key m (kbd "o") #'my/gr-test-show-output)
    (define-key m (kbd "?") #'my/gr-test-help)
    (define-key m (kbd "RET") #'my/gr-test-jump)
    (define-key m (kbd "q") #'quit-window)
    m)
  "Keymap for `my/gr-test-list-mode'.")

(defun my/gr-test-list--bind-evil-keys ()
  "Bind panel keys in evil normal / motion / visual states.
Evil's own operators (`r' = replace-char, `f' = find-char, `t' = till-char,
`c' = change) would otherwise shadow the panel commands."
  (when (fboundp 'evil-local-set-key)
    (dolist (state '(normal motion visual))
      (evil-local-set-key state (kbd "r")     #'my/gr-test-run-at-point)
      (evil-local-set-key state (kbd "RET")   #'my/gr-test-run-at-point)
      (evil-local-set-key state (kbd "t")     #'my/gr-test-run-all)
      (evil-local-set-key state (kbd "f")     #'my/gr-test-run-failed)
      (evil-local-set-key state (kbd "a")     #'my/gr-test-add)
      (evil-local-set-key state (kbd "g")     #'my/gr-test-refresh)
      (evil-local-set-key state (kbd "c")     #'my/gr-test-clear)
      (evil-local-set-key state (kbd "o")     #'my/gr-test-show-output)
      (evil-local-set-key state (kbd "?")     #'my/gr-test-help)
      (evil-local-set-key state (kbd "q")     #'quit-window))))

(defun my/gr--header-line ()
  "Build the always-visible header line with live counts."
  (let* ((running (my/gr--running-count))
         (waiting (cl-count-if (lambda (t_) (eq (plist-get t_ :status) 'waiting)) my/gr-tests))
         (pass (cl-count-if (lambda (t_) (eq (plist-get t_ :status) 'pass)) my/gr-tests))
         (fail (cl-count-if (lambda (t_) (eq (plist-get t_ :status) 'fail)) my/gr-tests))
         (total (length my/gr-tests)))
    (concat
     (propertize " graph-runner tests " 'face 'my/gr-test-header)
     "  "
     (if (> running 0)
         (concat (my/gr--status-icon 'running)
                 (propertize (format " %d running" running) 'face 'my/gr-test-running))
       (propertize "● idle" 'face 'my/gr-test-idle))
     (when (> waiting 0)
       (concat "  "
               (my/gr--status-icon 'waiting)
               (propertize (format " %d queued" waiting) 'face 'my/gr-test-waiting)))
     "  "
     (propertize (format "%d ✓" pass) 'face 'my/gr-test-pass)
     "  "
     (propertize (format "%d ✗" fail) 'face (if (> fail 0) 'my/gr-test-fail 'my/gr-test-idle))
     "  "
     (propertize (format "%d / %d passed" pass total) 'face 'shadow))))

(defun my/gr--footer-sep ()
  (propertize "  " 'face 'my/gr-test-footer-sep))

(defun my/gr--footer-pair (key desc)
  "Render one KEY / DESC pair for the footer line."
  (concat (propertize key 'face 'my/gr-test-footer-key)
          " "
          (propertize desc 'face 'my/gr-test-footer-desc)))

(defun my/gr--footer-line ()
  "Build the always-visible footer line describing every available key."
  (let ((sep (my/gr--footer-sep)))
    (concat
     (my/gr--footer-pair "r" "run at point")
     sep (my/gr--footer-pair "RET" "run / open")
     sep (my/gr--footer-pair "t" "run all")
     sep (my/gr--footer-pair "f" "re-run failed")
     sep (my/gr--footer-pair "g" "refresh scan")
     sep (my/gr--footer-pair "c" "clear")
     sep (my/gr--footer-pair "o" "show output")
     sep (my/gr--footer-pair "?" "help")
     sep (my/gr--footer-pair "q" "quit"))))

(defun my/gr--install-footer-modeline ()
  "Force our footer modeline, overriding Doom's per-buffer modeline."
  (when (derived-mode-p 'my/gr-test-list-mode)
    (setq mode-line-format '(:eval (my/gr--footer-line)))))

(define-derived-mode my/gr-test-list-mode tabulated-list-mode "GR Tests"
  "Persistent test-runner panel for graph-runner.
\\{my/gr-test-list-mode-map}"
  (setq tabulated-list-format `[("Status" ,my/gr-status-col-width t) ("Test" 50 t) ("Package" 40 t)])
  (setq tabulated-list-padding 2)
  (tabulated-list-init-header)
  (setq header-line-format '(:eval (my/gr--header-line)))
  ;; Repurpose the bottom modeline area to show key descriptions.
  ;; doom-modeline sets its format on `after-change-major-mode-hook',
  ;; which runs AFTER this mode body, so we install our own hook entry
  ;; (appended) to win the race.
  (add-hook 'after-change-major-mode-hook #'my/gr--install-footer-modeline nil t)
  (add-hook 'my/gr-test-list-mode-hook #'my/gr--install-footer-modeline nil t)
  (add-hook 'tabulated-list-revert-hook #'my/gr-test-refresh nil t)
  (my/gr-test-list--bind-evil-keys))

(provide 'my/gr-test-list)
