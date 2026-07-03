;;; pedregal-sugar-mode.el --- Visual sugar for idiomatic Go patterns via tree-sitter -*- lexical-binding: t; -*-

(require 'treesit)
(require 'cl-lib)

(defgroup pedregal-sugar nil
  "Visual sugar for Go code using tree-sitter."
  :group 'go)

(defface pedregal-sugar-throw-face
  '((t :inherit font-lock-warning-face))
  "Face for the `or throw' suffix in pedregal-sugar collapsed forms.")

(defface pedregal-sugar-muted-face
  '((t :inherit font-lock-comment-face))
  "Face for de-emphasized call expressions (events, logging).")

;; OKLab color space — perceptually uniform, equal L steps look equal across hues.
;; ref: https://bottosson.github.io/posts/oklab/

(defun pedregal-sugar--blend-hex (fg bg factor)
  "Scale FG's HSL lightness to FACTOR of its delta from BG, preserving hue/saturation.
FACTOR 1.0 = original color, 0.0 = indistinguishable from background."
  (let ((fg-rgb (color-name-to-rgb fg))
        (bg-rgb (color-name-to-rgb bg)))
    (when (and fg-rgb bg-rgb)
      (let* ((fg-hsl (apply #'color-rgb-to-hsl fg-rgb))
             (bg-hsl (apply #'color-rgb-to-hsl bg-rgb))
             (bg-l   (nth 2 bg-hsl))
             (new-l  (+ bg-l (* (- (nth 2 fg-hsl) bg-l) factor)))
             (new-rgb (color-hsl-to-rgb (nth 0 fg-hsl) (nth 1 fg-hsl) new-l)))
        (apply #'color-rgb-to-hex (append new-rgb '(2)))))))

(defun pedregal-sugar--reset-faces ()
  "Forcibly re-apply face definitions (defface is a no-op after first load)."
  (set-face-attribute 'pedregal-sugar-muted-face nil
                      :inherit 'font-lock-comment-face
                      :foreground 'unspecified)
  (set-face-attribute 'pedregal-sugar-throw-face nil
                      :inherit 'font-lock-warning-face
                      :foreground 'unspecified))

;;; ── Pattern registration ────────────────────────────────────────────────────
;;
;; To add a new pattern, define:
;;   1. A buffer-local var for entries:  (defvar-local pedregal-sugar--mything nil)
;;   2. A buffer-local var for revealed: (defvar-local pedregal-sugar--mything-revealed nil)
;;   3. scan-fn   : (root) → list of raw match data
;;   4. build-fn  : (raw)  → vector | nil
;;                  Entry MUST start with [zone-start zone-end ...].
;;                  zone-start/end are the cursor hot-zone for reveal-on-point.
;;   5. ov-indices: list of ints — overlay slots within the entry vector
;;   6. rehide-fn : (entry) → void — recreate overlays from stored positions
;;                  Called on cold path (cursor leaves region); may use tree-sitter.
;;   7. (optional) invalidate-fn: (beg end) → void — partial invalidation on edit;
;;                  defaults to full rebuild of this pattern.
;;
;; Then call (pedregal-sugar-register-pattern ...) at the bottom of the file.

(cl-defstruct (pedregal-sugar-pattern (:constructor pedregal-sugar--make-pattern))
  name entries-var revealed-var scan-fn build-fn ov-indices rehide-fn
  (invalidate-fn nil))

(defvar pedregal-sugar--patterns nil
  "List of registered `pedregal-sugar-pattern' structs (most-recently-added first).")

(defun pedregal-sugar-register-pattern (p)
  "Register pattern P, replacing any existing pattern with the same name."
  (setq pedregal-sugar--patterns
        (cons p (cl-remove (pedregal-sugar-pattern-name p) pedregal-sugar--patterns
                           :key #'pedregal-sugar-pattern-name))))

;;; ── Generic engine ──────────────────────────────────────────────────────────

(defun pedregal-sugar--entry-hidden-p (entry ov-indices)
  "Return non-nil if any overlay slot in ENTRY at OV-INDICES is live."
  (cl-some (lambda (i) (aref entry i)) ov-indices))

(defun pedregal-sugar--clear-entry-overlays (entry ov-indices)
  (dolist (i ov-indices)
    (when (< i (length entry))
      (let ((val (aref entry i)))
        (if (listp val)
            (dolist (ov val) (when (and ov (overlay-buffer ov)) (delete-overlay ov)))
          (when (and val (overlay-buffer val)) (delete-overlay val))))
      (aset entry i nil))))

(defun pedregal-sugar--clear-pattern (p)
  (let ((ev (pedregal-sugar-pattern-entries-var p))
        (rv (pedregal-sugar-pattern-revealed-var p))
        (oi (pedregal-sugar-pattern-ov-indices p)))
    (dolist (e (symbol-value ev))
      (pedregal-sugar--clear-entry-overlays e oi))
    (set ev nil)
    (set rv nil)))

(defun pedregal-sugar--go-parser-p ()
  "Return non-nil if the current buffer has a live Go tree-sitter parser."
  (and (treesit-available-p)
       (treesit-language-available-p 'go)
       (treesit-parser-list nil 'go)))

(defun pedregal-sugar--build-pattern-cache (p)
  "Clear and fully rebuild overlay cache for pattern P in current buffer."
  (pedregal-sugar--clear-pattern p)
  (when (pedregal-sugar--go-parser-p)
    (let ((ev       (pedregal-sugar-pattern-entries-var p))
          (scan-fn  (pedregal-sugar-pattern-scan-fn p))
          (build-fn (pedregal-sugar-pattern-build-fn p))
          (root     (treesit-buffer-root-node 'go)))
      (set ev (delq nil (mapcar build-fn (funcall scan-fn root)))))))

(defun pedregal-sugar--in-range-p (pos end zone-start zone-end)
  "Return non-nil if [POS, END) overlaps [ZONE-START, ZONE-END)."
  (and (< pos zone-end) (> end zone-start)))

(defun pedregal-sugar--process-pattern (pos p &optional sel-end)
  "Reveal/rehide for pattern P at buffer position POS.
When SEL-END is non-nil, reveal all entries overlapping [POS, SEL-END).
Hot path — only integer comparisons and overlay slot reads."
  (let* ((ev       (pedregal-sugar-pattern-entries-var p))
         (rv       (pedregal-sugar-pattern-revealed-var p))
         (oi       (pedregal-sugar-pattern-ov-indices p))
         (rehide   (pedregal-sugar-pattern-rehide-fn p))
         (entries  (symbol-value ev))
         (revealed (symbol-value rv))
         (rend     (or sel-end (1+ pos))))
    ;; Rehide entries whose zone the cursor/selection has left
    (when revealed
      (let (still)
        (dolist (range revealed)
          (if (pedregal-sugar--in-range-p pos rend (car range) (cdr range))
              (push range still)
            (let ((entry (cl-find-if (lambda (e)
                                       (and (= (aref e 0) (car range))
                                            (= (aref e 1) (cdr range))))
                                     entries)))
              (when entry (funcall rehide entry)))))
        (set rv still)))
    ;; Reveal all entries overlapping cursor/selection
    (dolist (entry entries)
      (when (and (pedregal-sugar--in-range-p pos rend (aref entry 0) (aref entry 1))
                 (pedregal-sugar--entry-hidden-p entry oi))
        (pedregal-sugar--clear-entry-overlays entry oi)
        (set rv (cons (cons (aref entry 0) (aref entry 1))
                      (symbol-value rv)))))))

;;; ── Buffer-local core state ─────────────────────────────────────────────────

(defvar-local pedregal-sugar--last-point nil)
(defvar-local pedregal-sugar--last-sel-end nil)
(defvar-local pedregal-sugar--change-timer nil)

;;; ── Mode hooks ──────────────────────────────────────────────────────────────

(defun pedregal-sugar--post-command ()
  "Reveal overlay under point/selection; rehide overlays point has left. Hot path."
  (let ((pos (point))
        (sel-end (when (use-region-p) (region-end))))
    (unless (and (eq pos pedregal-sugar--last-point)
                 (eq sel-end pedregal-sugar--last-sel-end))
      (setq pedregal-sugar--last-point   pos
            pedregal-sugar--last-sel-end sel-end)
      (dolist (p pedregal-sugar--patterns)
        (pedregal-sugar--process-pattern pos p sel-end)))))

(defun pedregal-sugar--clear-all ()
  (dolist (p pedregal-sugar--patterns)
    (pedregal-sugar--clear-pattern p)))

(defun pedregal-sugar--build-all-caches ()
  (dolist (p pedregal-sugar--patterns)
    (pedregal-sugar--build-pattern-cache p)))

(defun pedregal-sugar--on-change (beg end &rest _)
  (when pedregal-sugar--change-timer
    (cancel-timer pedregal-sugar--change-timer))
  (setq pedregal-sugar--change-timer
        (run-with-idle-timer
         0.3 nil
         (lambda (buf b e)
           (when (buffer-live-p buf)
             (with-current-buffer buf
               (dolist (p pedregal-sugar--patterns)
                 (let ((inv (pedregal-sugar-pattern-invalidate-fn p)))
                   (if inv
                       (funcall inv b e)
                     (pedregal-sugar--build-pattern-cache p)))))))
         (current-buffer) beg end)))

;;;###autoload
(define-minor-mode pedregal-sugar-mode
  "Visual sugar for idiomatic Go patterns using invisible overlays."
  :lighter " GoSugar"
  (if pedregal-sugar-mode
      (progn
        (unless (and (treesit-available-p) (treesit-language-available-p 'go))
          (user-error "pedregal-sugar-mode requires tree-sitter with Go grammar"))
        ;; Nuke any stale entries from a previous session or hot-reload
        ;; before registering hooks, so post-command never sees old state.
        (pedregal-sugar--clear-all)
        (add-to-invisibility-spec '(pedregal-sugar . nil))
        (add-hook 'after-change-functions #'pedregal-sugar--on-change nil t)
        (add-hook 'post-command-hook #'pedregal-sugar--post-command nil t)
        (pedregal-sugar--build-all-caches)
        (force-window-update (current-buffer)))
    (remove-from-invisibility-spec '(pedregal-sugar . nil))
    (remove-hook 'after-change-functions #'pedregal-sugar--on-change t)
    (remove-hook 'post-command-hook #'pedregal-sugar--post-command t)
    (when pedregal-sugar--change-timer
      (cancel-timer pedregal-sugar--change-timer)
      (setq pedregal-sugar--change-timer nil))
    (pedregal-sugar--clear-all)))

;;; ── Helpers shared by patterns ──────────────────────────────────────────────

(defun pedregal-sugar--nil-node-p (node)
  "Return non-nil if NODE is the nil literal (handles both grammar variants)."
  (or (string= (treesit-node-type node) "nil")
      (and (string= (treesit-node-type node) "identifier")
           (string= (treesit-node-text node t) "nil"))))

(defun pedregal-sugar--expr-list-children (el)
  "Return all expression children of expression_list EL, skipping commas.
Uses all children (named + unnamed) so anonymous nil nodes are included."
  (let (exprs)
    (dotimes (i (treesit-node-child-count el nil))
      (let ((child (treesit-node-child el i nil)))
        (unless (string= (treesit-node-type child) ",")
          (push child exprs))))
    (nreverse exprs)))

(defun pedregal-sugar--node-text (node)
  (treesit-node-text node t))

(defun pedregal-sugar--node-children (node)
  (let ((count (treesit-node-child-count node t)) children)
    (dotimes (i count)
      (push (treesit-node-child node i t) children))
    (nreverse children)))

(defun pedregal-sugar--leading-tabs (pos)
  "Count leading tab characters on the line containing POS."
  (save-excursion
    (goto-char pos)
    (beginning-of-line)
    (let ((start (point)))
      (skip-chars-forward "\t")
      (- (point) start))))

(defun pedregal-sugar--make-invis-ov (start end)
  (let ((ov (make-overlay start end nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'invisible 'pedregal-sugar)
    (overlay-put ov 'evaporate t)
    ov))

;;; ── Pattern: err-pairs ──────────────────────────────────────────────────────
;;
;; Collapses:  result, err := f()
;;             if err != nil { return ..., err }
;; Into:       result := f() or throw

(defvar-local pedregal-sugar--pairs nil)
(defvar-local pedregal-sugar--pairs-revealed nil)

(defun pedregal-sugar--lhs-has-err-p (lhs)
  (cl-some (lambda (c)
              (and (string= (treesit-node-type c) "identifier")
                   (string= (pedregal-sugar--node-text c) "err")))
            (pedregal-sugar--node-children lhs)))

(defun pedregal-sugar--if-checks-err-p (if-node)
  (let ((cond (treesit-node-child-by-field-name if-node "condition")))
    (and cond
         (string= (treesit-node-type cond) "binary_expression")
         (let ((l  (treesit-node-child-by-field-name cond "left"))
               (r  (treesit-node-child-by-field-name cond "right"))
               (op (treesit-node-child-by-field-name cond "operator")))
           (and l r op
                (string= (pedregal-sugar--node-text l)  "err")
                (string= (pedregal-sugar--node-text r)  "nil")
                (string= (pedregal-sugar--node-text op) "!="))))))

(defun pedregal-sugar--if-body-is-simple-return-p (if-node)
  (let ((body (treesit-node-child-by-field-name if-node "consequence")))
    (when body
      (let ((stmts (pedregal-sugar--node-children body)))
        (and (= (length stmts) 1)
             (string= (treesit-node-type (car stmts)) "return_statement"))))))

(defun pedregal-sugar--scan-pairs (root)
  (let (result stack)
    (push root stack)
    (while stack
      (let* ((node (pop stack))
             (kids (pedregal-sugar--node-children node))
             (len  (length kids))
             (i    0))
        (while (< i len)
          (let ((child (nth i kids)))
            (if (string= (treesit-node-type child) "short_var_declaration")
                (let* ((lhs  (treesit-node-child-by-field-name child "left"))
                       (rhs  (treesit-node-child-by-field-name child "right"))
                       (next (nth (1+ i) kids)))
                  (when (and lhs rhs next
                             (string= (treesit-node-type next) "if_statement")
                             (pedregal-sugar--lhs-has-err-p lhs)
                             (pedregal-sugar--if-checks-err-p next)
                             (pedregal-sugar--if-body-is-simple-return-p next))
                    (push (cons child next) result)))
              (push child stack))
            (setq i (1+ i))))))
    result))


(defun pedregal-sugar--pair-hide-range (decl)
  "Return (hide-start . hide-end) for the err-related noise in DECL's LHS.
For `result, err := rhs()' returns range of `, err'.
For `err := rhs()' returns range of `err := ' (up to start of RHS)."
  (let* ((lhs      (treesit-node-child-by-field-name decl "left"))
         (rhs      (treesit-node-child-by-field-name decl "right"))
         (all-kids (let (acc)
                     (dotimes (i (treesit-node-child-count lhs nil))
                       (push (treesit-node-child lhs i nil) acc))
                     (nreverse acc)))
         (err-node (cl-find-if (lambda (c)
                                 (and (string= (treesit-node-type c) "identifier")
                                      (string= (treesit-node-text c t) "err")))
                               all-kids))
         (err-idx  (cl-position err-node all-kids :test #'treesit-node-eq))
         (has-others (cl-some (lambda (c)
                                (and (string= (treesit-node-type c) "identifier")
                                     (not (string= (treesit-node-text c t) "err"))))
                              all-kids)))
    (if has-others
        ;; Hide the `, err' part: from comma before err to end of err
        (let ((comma (when (and err-idx (> err-idx 0))
                       (nth (1- err-idx) all-kids))))
          (cons (if comma (treesit-node-start comma) (treesit-node-start err-node))
                (treesit-node-end err-node)))
      ;; Hide `err := ' prefix: from decl start to rhs start
      (cons (treesit-node-start decl)
            (treesit-node-start rhs)))))

(defun pedregal-sugar--make-throw-display-ov (de)
  "Make a display overlay on DE..(1+DE) showing \" or throw\" with throw face."
  (let ((ov (make-overlay de (1+ de) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize " or throw" 'face 'pedregal-sugar-throw-face))
    (overlay-put ov 'evaporate t)
    ov))

(defun pedregal-sugar--build-pair-entry (raw)
  (let* ((decl      (car raw))
         (if-s      (cdr raw))
         (ds        (treesit-node-start decl))
         (de        (treesit-node-end decl))
         (ie        (treesit-node-end if-s))
         (hide      (pedregal-sugar--pair-hide-range decl))
         (hs        (car hide))
         (he        (cdr hide))
         (ov-hide   (pedregal-sugar--make-invis-ov hs he))
         (ov-throw  (pedregal-sugar--make-throw-display-ov de))
         (ov-if     (pedregal-sugar--make-invis-ov (1+ de) ie)))
    ;; [zone-start zone-end hide-start hide-end de if-end ov-hide ov-throw ov-if]
    ;;   0          1        2          3        4   5      6       7        8
    ;; zone-end is (1+ ie) so cursor landing right after `}' also triggers reveal
    (vector ds (1+ ie) hs he de ie ov-hide ov-throw ov-if)))

(defun pedregal-sugar--rehide-pair (entry)
  (aset entry 6 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3)))
  (aset entry 7 (pedregal-sugar--make-throw-display-ov (aref entry 4)))
  (aset entry 8 (pedregal-sugar--make-invis-ov (1+ (aref entry 4)) (aref entry 5))))

(defun pedregal-sugar--invalidate-pairs (beg end)
  (when (and (treesit-available-p) (treesit-language-available-p 'go))
    (let (affected unaffected)
      (dolist (e pedregal-sugar--pairs)
        (if (and (< (aref e 0) end) (> (aref e 1) beg))
            (push e affected)
          (push e unaffected)))
      (dolist (e affected)
        (pedregal-sugar--clear-entry-overlays e '(6 7 8)))
      (let* ((root  (treesit-buffer-root-node))
             (node  (treesit-node-descendant-for-range root beg end t))
             (scope (treesit-parent-until
                     node
                     (lambda (n)
                       (member (treesit-node-type n)
                               '("block" "function_declaration"
                                 "method_declaration" "func_literal")))))
             (new-entries
              (delq nil
                    (mapcar
                     (lambda (raw)
                       (let ((ds (treesit-node-start (car raw)))
                             (ie (treesit-node-end   (cdr raw))))
                         (unless (cl-find-if (lambda (e)
                                               (and (= (aref e 0) ds)
                                                    (= (aref e 1) ie)))
                                             unaffected)
                           (pedregal-sugar--build-pair-entry raw))))
                     (pedregal-sugar--scan-pairs (or scope root))))))
        (setq pedregal-sugar--pairs (append unaffected new-entries))))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name          'pairs
  :entries-var   'pedregal-sugar--pairs
  :revealed-var  'pedregal-sugar--pairs-revealed
  :scan-fn       #'pedregal-sugar--scan-pairs
  :build-fn      #'pedregal-sugar--build-pair-entry
  :ov-indices    '(6 7 8)
  :rehide-fn     #'pedregal-sugar--rehide-pair
  :invalidate-fn #'pedregal-sugar--invalidate-pairs))

;;; ── Pattern: builders ───────────────────────────────────────────────────────
;;
;; Collapses:  pkg.Foo_builder{ ... }.Build()
;; Into:       Foo{ ... }

(defvar-local pedregal-sugar--builders nil)
(defvar-local pedregal-sugar--builders-revealed nil)

(defun pedregal-sugar--scan-builders (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let* ((operand (treesit-node-child-by-field-name fn "operand"))
                     (field   (treesit-node-child-by-field-name fn "field"))
                     (fn-text (when field (pedregal-sugar--node-text field))))
                (when (and (string= fn-text "Build")
                           operand
                           (string= (treesit-node-type operand) "composite_literal"))
                  (let* ((tn (treesit-node-child-by-field-name operand "type"))
                         (tt (when tn (pedregal-sugar--node-text tn))))
                    (when (and tt (string-suffix-p "_builder" tt))
                      (push node result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-builder-entry (node)
  (let* ((fn        (treesit-node-child-by-field-name node "function"))
         (operand   (treesit-node-child-by-field-name fn "operand"))
         (type-node (treesit-node-child-by-field-name operand "type")))
    (when type-node
      (let* ((qualified    (string= (treesit-node-type type-node) "qualified_type"))
             (name-node    (if qualified
                               (treesit-node-child-by-field-name type-node "name")
                             type-node))
             (suffix-end   (treesit-node-end (or name-node type-node)))
             (suffix-start (- suffix-end 8))
             (operand-end  (treesit-node-end operand))
             (call-end     (treesit-node-end node))
             (pkg-start    (when qualified (treesit-node-start type-node)))
             (pkg-end      (when qualified (treesit-node-start name-node))))
        ;; [zone-start zone-end suffix-start suffix-end operand-end pkg-start pkg-end ov-suffix ov-call ov-pkg]
        ;;   0          1        2            3          4            5         6        7         8       9
        (vector (treesit-node-start node) call-end
                suffix-start suffix-end operand-end
                pkg-start pkg-end
                (pedregal-sugar--make-invis-ov suffix-start suffix-end)
                (pedregal-sugar--make-invis-ov operand-end call-end)
                (when pkg-start (pedregal-sugar--make-invis-ov pkg-start pkg-end)))))))

(defun pedregal-sugar--rehide-builder (entry)
  (aset entry 7 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3)))
  (aset entry 8 (pedregal-sugar--make-invis-ov (aref entry 4) (aref entry 1)))
  (aset entry 9 (when (aref entry 5)
                  (pedregal-sugar--make-invis-ov (aref entry 5) (aref entry 6)))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'builders
  :entries-var  'pedregal-sugar--builders
  :revealed-var 'pedregal-sugar--builders-revealed
  :scan-fn      #'pedregal-sugar--scan-builders
  :build-fn     #'pedregal-sugar--build-builder-entry
  :ov-indices   '(7 8 9)
  :rehide-fn    #'pedregal-sugar--rehide-builder))

;;; ── Pattern: wrappers ───────────────────────────────────────────────────────
;;
;; Collapses:  wrapperspb.String("x") → "x"
;;             ptr.To(v)              → v

(defvar-local pedregal-sugar--wrappers nil)
(defvar-local pedregal-sugar--wrappers-revealed nil)

(defconst pedregal-sugar--wrapperspb-fns
  '("String" "Int32" "Int64" "UInt32" "UInt64" "Float" "Double" "Bool" "Bytes"))

(defun pedregal-sugar--scan-wrappers (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let* ((operand (treesit-node-child-by-field-name fn "operand"))
                     (field   (treesit-node-child-by-field-name fn "field"))
                     (op-text (when operand (pedregal-sugar--node-text operand)))
                     (fn-text (when field   (pedregal-sugar--node-text field))))
                (when (and op-text fn-text
                           (or (and (string= op-text "wrapperspb")
                                    (member fn-text pedregal-sugar--wrapperspb-fns))
                               (and (string= op-text "ptr")
                                    (string= fn-text "To"))))
                  (let* ((args     (treesit-node-child-by-field-name node "arguments"))
                         (arg-list (when args (pedregal-sugar--node-children args))))
                    (when (= (length arg-list) 1)
                      (push (cons node (car arg-list)) result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-wrapper-entry (raw)
  (let* ((call     (car raw))
         (arg      (cdr raw))
         (cs       (treesit-node-start call))
         (ce       (treesit-node-end call))
         (arg-text (buffer-substring (treesit-node-start arg) (treesit-node-end arg)))
         (ov (make-overlay cs ce nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display arg-text)
    (overlay-put ov 'evaporate t)
    ;; [zone-start zone-end arg-text ov]
    ;;   0          1        2        3
    (vector cs ce arg-text ov)))

(defun pedregal-sugar--rehide-wrapper (entry)
  (let ((ov (make-overlay (aref entry 0) (aref entry 1) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (aref entry 2))
    (overlay-put ov 'evaporate t)
    (aset entry 3 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'wrappers
  :entries-var  'pedregal-sugar--wrappers
  :revealed-var 'pedregal-sugar--wrappers-revealed
  :scan-fn      #'pedregal-sugar--scan-wrappers
  :build-fn     #'pedregal-sugar--build-wrapper-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-wrapper))

;;; ── Pattern: return-throw ───────────────────────────────────────────────────
;;
;; Collapses:  return nil, X  → throw X   (any two-value return with nil first)
;;             return err     → throw err  (single identifier named "err")
;;
;; Entry:  [zone-start zone-end kw-end nil-end ov-kw ov-nil]
;;           0          1        2      3        4     5

(defvar-local pedregal-sugar--returns nil)
(defvar-local pedregal-sugar--returns-revealed nil)

(defun pedregal-sugar--scan-returns (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "return_statement")
          (let ((kids (pedregal-sugar--node-children node)))
            (when (= (length kids) 1)
              (let* ((el      (car kids))
                     (el-type (treesit-node-type el)))
                (cond
                 ;; return nil, X
                 ((string= el-type "expression_list")
                  (let ((exprs (pedregal-sugar--expr-list-children el)))
                    (when (and (= (length exprs) 2)
                               (pedregal-sugar--nil-node-p (car exprs)))
                      (push (list 'nil-err node (car exprs) (cadr exprs)) result))))
                 ;; return err  (bare single identifier named "err")
                 ((and (string= el-type "identifier")
                       (string= (pedregal-sugar--node-text el) "err"))
                  (push (list 'bare-err node el nil) result)))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-return-entry (raw)
  (let* ((kind    (car raw))
         (stmt    (cadr raw))
         (first   (caddr raw))
         (second  (cadddr raw))
         (ss      (treesit-node-start stmt))
         (se      (treesit-node-end stmt))
         (kw-end  (treesit-node-start first))
         (nil-end (if (eq kind 'nil-err)
                      (treesit-node-start second)
                    kw-end))
         (throw   (propertize "throw " 'face 'pedregal-sugar-throw-face))
         (ov-kw   (make-overlay ss kw-end nil t nil))
         (ov-nil  (when (> nil-end kw-end)
                    (pedregal-sugar--make-invis-ov kw-end nil-end))))
    (overlay-put ov-kw 'pedregal-sugar t)
    (overlay-put ov-kw 'display throw)
    (overlay-put ov-kw 'evaporate t)
    (vector ss se kw-end nil-end ov-kw ov-nil)))

(defun pedregal-sugar--rehide-return (entry)
  (let* ((ss      (aref entry 0))
         (kw-end  (aref entry 2))
         (nil-end (aref entry 3))
         (throw   (propertize "throw " 'face 'pedregal-sugar-throw-face))
         (ov-kw   (make-overlay ss kw-end nil t nil)))
    (overlay-put ov-kw 'pedregal-sugar t)
    (overlay-put ov-kw 'display throw)
    (overlay-put ov-kw 'evaporate t)
    (aset entry 4 ov-kw)
    (aset entry 5 (when (> nil-end kw-end)
                    (pedregal-sugar--make-invis-ov kw-end nil-end)))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'returns
  :entries-var  'pedregal-sugar--returns
  :revealed-var 'pedregal-sugar--returns-revealed
  :scan-fn      #'pedregal-sugar--scan-returns
  :build-fn     #'pedregal-sugar--build-return-entry
  :ov-indices   '(4 5)
  :rehide-fn    #'pedregal-sugar--rehide-return))

;;; ── Pattern: nil-suffix ─────────────────────────────────────────────────────
;;
;; Collapses:  return X, nil  → ↵ X✓   (replaces "return " with ↵, ", nil" with ✓)
;;
;; Entry:  [zone-start zone-end kw-end nil-start ov-kw ov-nil]
;;           0          1        2      3          4     5

(defvar-local pedregal-sugar--nil-suffix nil)
(defvar-local pedregal-sugar--nil-suffix-revealed nil)

(defun pedregal-sugar--scan-nil-suffix (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "return_statement")
          (let ((kids (pedregal-sugar--node-children node)))
            (when (= (length kids) 1)
              (let* ((el    (car kids)))
                (when (string= (treesit-node-type el) "expression_list")
                  (let ((exprs (pedregal-sugar--expr-list-children el)))
                    (when (and (= (length exprs) 2)
                               (pedregal-sugar--nil-node-p (cadr exprs)))
                      (push (cons node (car exprs)) result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--nil-suffix-make-ovs (ss kw-end nil-start se)
  (let ((ov-kw    (make-overlay ss kw-end nil t nil))
        (ov-nil   (make-overlay nil-start se nil t nil)))
    (overlay-put ov-kw  'pedregal-sugar t)
    (overlay-put ov-kw  'display (propertize "return " 'face 'font-lock-keyword-face))
    (overlay-put ov-kw  'evaporate t)
    (overlay-put ov-nil 'pedregal-sugar t)
    (overlay-put ov-nil 'display (propertize " ✓" 'face '(:family "TX-02" :inherit default)))
    (overlay-put ov-nil 'evaporate t)
    (cons ov-kw ov-nil)))

(defun pedregal-sugar--build-nil-suffix-entry (raw)
  (let* ((stmt      (car raw))
         (first-val (cdr raw))
         (ss        (treesit-node-start stmt))
         (se        (treesit-node-end stmt))
         (kw-end    (treesit-node-start first-val))
         (nil-start (treesit-node-end first-val))
         (ovs       (pedregal-sugar--nil-suffix-make-ovs ss kw-end nil-start se)))
    (vector ss se kw-end nil-start (car ovs) (cdr ovs))))

(defun pedregal-sugar--rehide-nil-suffix (entry)
  (let ((ovs (pedregal-sugar--nil-suffix-make-ovs
              (aref entry 0) (aref entry 2) (aref entry 3) (aref entry 1))))
    (aset entry 4 (car ovs))
    (aset entry 5 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'nil-suffix
  :entries-var  'pedregal-sugar--nil-suffix
  :revealed-var 'pedregal-sugar--nil-suffix-revealed
  :scan-fn      #'pedregal-sugar--scan-nil-suffix
  :build-fn     #'pedregal-sugar--build-nil-suffix-entry
  :ov-indices   '(4 5)
  :rehide-fn    #'pedregal-sugar--rehide-nil-suffix))

;;; ── Pattern: return-single ──────────────────────────────────────────────────
;;
;; Collapses:  return X    → ↵ X   (single-value return, not "err")
;;             return nil  → ↵ ∅
;;
;; Entry:  [zone-start zone-end kw-end val-start val-end ov-kw ov-val]
;;           0          1        2      3         4       5     6
;; ov-val is non-nil only for `return nil` (replaces "nil" with "∅")

(defvar-local pedregal-sugar--return-single nil)
(defvar-local pedregal-sugar--return-single-revealed nil)

(defun pedregal-sugar--fn-returns-only-error-p (node)
  "Return non-nil if NODE's nearest enclosing function returns only `error'."
  (let ((fn (treesit-parent-until
             node
             (lambda (n)
               (member (treesit-node-type n)
                       '("function_declaration" "method_declaration" "func_literal"))))))
    (when fn
      (let ((result (treesit-node-child-by-field-name fn "result")))
        (and result
             (string= (treesit-node-type result) "type_identifier")
             (string= (pedregal-sugar--node-text result) "error"))))))

(defun pedregal-sugar--scan-return-single (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "return_statement")
          (let ((kids (pedregal-sugar--node-children node)))
            (when (= (length kids) 1)
              (let* ((el      (car kids))
                     (el-type (treesit-node-type el)))
                (cond
                 ;; single bare identifier: any except "err"
                 ((string= el-type "identifier")
                  (unless (string= (pedregal-sugar--node-text el) "err")
                    (let ((is-throw (pedregal-sugar--fn-returns-only-error-p node)))
                      (push (list node el is-throw) result))))
                 ;; nil literal
                 ((string= el-type "nil")
                  (push (list node el nil) result))
                 ;; single-element expression_list
                 ((string= el-type "expression_list")
                  (let ((exprs (pedregal-sugar--expr-list-children el)))
                    (when (= (length exprs) 1)
                      (let* ((inner    (car exprs))
                             (is-throw (and (not (pedregal-sugar--nil-node-p inner))
                                            (pedregal-sugar--fn-returns-only-error-p node))))
                        (push (list node el is-throw) result))))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--return-single-make-ov (val-start val-end is-nil)
  (when is-nil
    (let ((ov (make-overlay val-start val-end nil t nil)))
      (overlay-put ov 'pedregal-sugar t)
      (overlay-put ov 'display (propertize "∅" 'face 'font-lock-constant-face))
      (overlay-put ov 'evaporate t)
      ov)))

(defun pedregal-sugar--build-return-single-entry (raw)
  (let* ((stmt      (nth 0 raw))
         (el        (nth 1 raw))
         (ss        (treesit-node-start stmt))
         (se        (treesit-node-end stmt))
         (val-start (treesit-node-start el))
         (val-end   (treesit-node-end el))
         (inner     (if (string= (treesit-node-type el) "expression_list")
                        (car (pedregal-sugar--expr-list-children el))
                      el))
         (is-nil    (pedregal-sugar--nil-node-p inner))
         (ov        (pedregal-sugar--return-single-make-ov val-start val-end is-nil)))
    ;; [ss se val-start val-end ov]
    (vector ss se val-start val-end ov)))

(defun pedregal-sugar--rehide-return-single (entry)
  (let* ((val-start (aref entry 2))
         (val-end   (aref entry 3))
         (is-nil    (string= (buffer-substring-no-properties val-start val-end) "nil")))
    (aset entry 4 (pedregal-sugar--return-single-make-ov val-start val-end is-nil))))

;; return-single disabled — no keyword or nil transformations
;; (pedregal-sugar-register-pattern
;;  (pedregal-sugar--make-pattern
;;   :name         'return-single
;;   :entries-var  'pedregal-sugar--return-single
;;   :revealed-var 'pedregal-sugar--return-single-revealed
;;   :scan-fn      #'pedregal-sugar--scan-return-single
;;   :build-fn     #'pedregal-sugar--build-return-single-entry
;;   :ov-indices   '(4)
;;   :rehide-fn    #'pedregal-sugar--rehide-return-single))

;;; ── Pattern: bail ───────────────────────────────────────────────────────────
;;
;; Collapses:  if x == nil { return nil }  → bail if x == nil
;;
;; Entry:  [zone-start zone-end display-str ov]
;;           0          1        2           3

(defvar-local pedregal-sugar--bail nil)
(defvar-local pedregal-sugar--bail-revealed nil)

(defun pedregal-sugar--scan-bail (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "if_statement")
          (let* ((cond (treesit-node-child-by-field-name node "condition"))
                 (body (treesit-node-child-by-field-name node "consequence"))
                 (alt  (treesit-node-child-by-field-name node "alternative")))
            (when (and cond body (not alt)
                       (string= (treesit-node-type cond) "binary_expression"))
              (let* ((op    (treesit-node-child-by-field-name cond "operator"))
                     (left  (treesit-node-child-by-field-name cond "left"))
                     (right (treesit-node-child-by-field-name cond "right")))
                (when (and op left right
                           (string= (treesit-node-text op t) "==")
                           (or (pedregal-sugar--nil-node-p left)
                               (pedregal-sugar--nil-node-p right)))
                  (let ((stmts (pedregal-sugar--node-children body)))
                    (when (= (length stmts) 1)
                      (let ((ret-text (string-trim (treesit-node-text (car stmts) t))))
                        (when (string= ret-text "return nil")
                          (let* ((non-nil (if (pedregal-sugar--nil-node-p left) right left))
                                 (cond-str (concat (treesit-node-text non-nil t) " == nil")))
                            (push (cons node cond-str) result)))))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--bail-make-display (cond-str)
  (concat (propertize "bail" 'face 'pedregal-sugar-throw-face)
          (propertize (concat " if " cond-str) 'face 'default)))

(defun pedregal-sugar--build-bail-entry (raw)
  (let* ((node     (car raw))
         (cond-str (cdr raw))
         (ss       (treesit-node-start node))
         (se       (treesit-node-end node))
         (disp     (pedregal-sugar--bail-make-display cond-str))
         (ov       (make-overlay ss se nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display disp)
    (overlay-put ov 'evaporate t)
    (vector ss se disp ov)))

(defun pedregal-sugar--rehide-bail (entry)
  (let ((ov (make-overlay (aref entry 0) (aref entry 1) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (aref entry 2))
    (overlay-put ov 'evaporate t)
    (aset entry 3 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'bail
  :entries-var  'pedregal-sugar--bail
  :revealed-var 'pedregal-sugar--bail-revealed
  :scan-fn      #'pedregal-sugar--scan-bail
  :build-fn     #'pedregal-sugar--build-bail-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-bail))

;;; ── Pattern: context-type ───────────────────────────────────────────────────
;;
;; Collapses:  context.Context → Ctx
;;
;; Entry:  [zone-start zone-end ov]
;;           0          1        2

(defvar-local pedregal-sugar--context-type nil)
(defvar-local pedregal-sugar--context-type-revealed nil)

(defun pedregal-sugar--scan-context-type (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "qualified_type")
          (let ((pkg  (treesit-node-child-by-field-name node "package"))
                (name (treesit-node-child-by-field-name node "name")))
            (when (and pkg name
                       (string= (pedregal-sugar--node-text pkg)  "context")
                       (string= (pedregal-sugar--node-text name) "Context"))
              (push node result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-context-type-entry (node)
  (let* ((ss (treesit-node-start node))
         (se (treesit-node-end node))
         (ov (make-overlay ss se nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize "Ctx" 'face 'font-lock-type-face))
    (overlay-put ov 'evaporate t)
    (vector ss se ov)))

(defun pedregal-sugar--rehide-context-type (entry)
  (let ((ov (make-overlay (aref entry 0) (aref entry 1) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize "Ctx" 'face 'font-lock-type-face))
    (overlay-put ov 'evaporate t)
    (aset entry 2 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'context-type
  :entries-var  'pedregal-sugar--context-type
  :revealed-var 'pedregal-sugar--context-type-revealed
  :scan-fn      #'pedregal-sugar--scan-context-type
  :build-fn     #'pedregal-sugar--build-context-type-entry
  :ov-indices   '(2)
  :rehide-fn    #'pedregal-sugar--rehide-context-type))

;;; ── Pattern: pkg-qualifier ──────────────────────────────────────────────────
;;
;; Hides the `pkg.' prefix on any qualified_type reference:
;;   future.Future[T] → Future[~]    pb.Foo → Foo    gr.Node[~] → Node[~]
;; Skips context.Context — handled by context-type with the `Ctx' abbreviation.
;;
;; Entry:  [zone-start zone-end name-start ov]
;;           0          1        2          3

(defvar-local pedregal-sugar--pkg-qualifier nil)
(defvar-local pedregal-sugar--pkg-qualifier-revealed nil)

(defun pedregal-sugar--scan-pkg-qualifier (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "qualified_type")
          (let ((pkg  (treesit-node-child-by-field-name node "package"))
                (name (treesit-node-child-by-field-name node "name")))
            (when (and pkg name
                       (not (and (string= (pedregal-sugar--node-text pkg)  "context")
                                 (string= (pedregal-sugar--node-text name) "Context"))))
              (push node result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-pkg-qualifier-entry (node)
  (let* ((ss         (treesit-node-start node))
         (se         (treesit-node-end node))
         (name-node  (treesit-node-child-by-field-name node "name"))
         (name-start (treesit-node-start name-node))
         (ov         (pedregal-sugar--make-invis-ov ss name-start)))
    (vector ss se name-start ov)))

(defun pedregal-sugar--rehide-pkg-qualifier (entry)
  (aset entry 3 (pedregal-sugar--make-invis-ov (aref entry 0) (aref entry 2))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'pkg-qualifier
  :entries-var  'pedregal-sugar--pkg-qualifier
  :revealed-var 'pedregal-sugar--pkg-qualifier-revealed
  :scan-fn      #'pedregal-sugar--scan-pkg-qualifier
  :build-fn     #'pedregal-sugar--build-pkg-qualifier-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-pkg-qualifier))

;;; ── Pattern: expr-qualifier ─────────────────────────────────────────────────
;;
;; Hides the `pkg.' prefix on package-qualified expression references:
;;   return future.Suspendable  →  return Suspendable
;;   future.MergeAll(...)       →  MergeAll(...)
;;
;; Only fires when the operand matches an imported package name in this file,
;; so `resp.CourierID' and `n.getProfile' are left untouched.
;;
;; Entry:  [zone-start zone-end field-start ov]
;;           0          1        2           3

(defvar-local pedregal-sugar--expr-qualifier nil)
(defvar-local pedregal-sugar--expr-qualifier-revealed nil)

(defun pedregal-sugar--collect-imported-packages (root)
  "Return a hash-table of package names imported in ROOT's file."
  (let ((pkgs (make-hash-table :test 'equal))
        (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "import_spec")
          (let ((name-node (treesit-node-child-by-field-name node "name"))
                (path-node (treesit-node-child-by-field-name node "path")))
            (when path-node
              (let* ((raw     (pedregal-sugar--node-text path-node))
                     (path    (string-trim raw "\"" "\""))
                     (segment (car (last (split-string path "/")))))
                (cond
                 ;; explicit alias (but not _ or .)
                 ((and name-node
                       (not (member (pedregal-sugar--node-text name-node) '("_" "."))))
                  (puthash (pedregal-sugar--node-text name-node) t pkgs))
                 ;; no alias — use last path segment
                 ((not name-node)
                  (puthash segment t pkgs)))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    pkgs))

(defun pedregal-sugar--scan-expr-qualifier (root)
  (let ((imports (pedregal-sugar--collect-imported-packages root))
        result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "selector_expression")
          (let* ((operand (treesit-node-child-by-field-name node "operand"))
                 (field   (treesit-node-child-by-field-name node "field")))
            (when (and operand field
                       (string= (treesit-node-type operand) "identifier")
                       (gethash (pedregal-sugar--node-text operand) imports))
              (push node result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-expr-qualifier-entry (node)
  (let* ((ss          (treesit-node-start node))
         (se          (treesit-node-end node))
         (field-node  (treesit-node-child-by-field-name node "field"))
         (field-start (treesit-node-start field-node))
         (ov          (pedregal-sugar--make-invis-ov ss field-start)))
    (vector ss se field-start ov)))

(defun pedregal-sugar--rehide-expr-qualifier (entry)
  (aset entry 3 (pedregal-sugar--make-invis-ov (aref entry 0) (aref entry 2))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'expr-qualifier
  :entries-var  'pedregal-sugar--expr-qualifier
  :revealed-var 'pedregal-sugar--expr-qualifier-revealed
  :scan-fn      #'pedregal-sugar--scan-expr-qualifier
  :build-fn     #'pedregal-sugar--build-expr-qualifier-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-expr-qualifier))

;;; ── Pattern: generic-args ───────────────────────────────────────────────────
;;
;; Collapses:  [T]      → ~    (any type_arguments on a generic_type)
;; Zone is the full generic_type so it reveals together with future-type et al.
;;
;; Entry:  [zone-start zone-end args-start args-end ov]
;;           0          1        2          3        4

(defvar-local pedregal-sugar--generic-args nil)
(defvar-local pedregal-sugar--generic-args-revealed nil)

(defun pedregal-sugar--scan-generic-args (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "generic_type")
          (let ((type-args (treesit-node-child-by-field-name node "type_arguments")))
            (when type-args
              (push (cons node type-args) result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-generic-args-entry (raw)
  (let* ((generic   (car raw))
         (type-args (cdr raw))
         (zs        (treesit-node-start generic))
         (ze        (1+ (treesit-node-end generic)))
         (as        (treesit-node-start type-args))
         (ae        (treesit-node-end type-args))
         ;; Hide only the content between [ and ], keeping brackets visible
         (ov        (make-overlay (1+ as) (1- ae) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize "~" 'face 'pedregal-sugar-muted-face))
    (overlay-put ov 'evaporate t)
    (vector zs ze as ae ov)))

(defun pedregal-sugar--rehide-generic-args (entry)
  (let ((ov (make-overlay (1+ (aref entry 2)) (1- (aref entry 3)) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize "~" 'face 'pedregal-sugar-muted-face))
    (overlay-put ov 'evaporate t)
    (aset entry 4 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'generic-args
  :entries-var  'pedregal-sugar--generic-args
  :revealed-var 'pedregal-sugar--generic-args-revealed
  :scan-fn      #'pedregal-sugar--scan-generic-args
  :build-fn     #'pedregal-sugar--build-generic-args-entry
  :ov-indices   '(4)
  :rehide-fn    #'pedregal-sugar--rehide-generic-args))

;;; ── Pattern: trailing-comma ─────────────────────────────────────────────────
;;
;; Hides the trailing comma on the last element before `}' or `)':
;;   pb.Foo{A: 1,}  →  pb.Foo{A: 1}
;;   foo(a, b, c,)  →  foo(a, b, c)
;;
;; Entry:  [zone-start zone-end comma-start comma-end ov]
;;           0          1        2           3         4

(defvar-local pedregal-sugar--trailing-comma nil)
(defvar-local pedregal-sugar--trailing-comma-revealed nil)

(defun pedregal-sugar--scan-trailing-comma (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (member type '("literal_value" "argument_list"))
          (let* ((n    (treesit-node-child-count node nil))
                 (last (when (> n 0) (treesit-node-child node (1- n) nil)))
                 (prev (when (> n 1) (treesit-node-child node (- n 2) nil))))
            (when (and last prev (string= (treesit-node-type prev) ","))
              (push (cons node prev) result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-trailing-comma-entry (raw)
  (let* ((parent (car raw))
         (comma  (cdr raw))
         (zs     (treesit-node-start parent))
         (ze     (1+ (treesit-node-end parent)))
         (cs     (treesit-node-start comma))
         (ce     (treesit-node-end comma))
         (ov     (pedregal-sugar--make-invis-ov cs ce)))
    (vector zs ze cs ce ov)))

(defun pedregal-sugar--rehide-trailing-comma (entry)
  (aset entry 4 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'trailing-comma
  :entries-var  'pedregal-sugar--trailing-comma
  :revealed-var 'pedregal-sugar--trailing-comma-revealed
  :scan-fn      #'pedregal-sugar--scan-trailing-comma
  :build-fn     #'pedregal-sugar--build-trailing-comma-entry
  :ov-indices   '(4)
  :rehide-fn    #'pedregal-sugar--rehide-trailing-comma))

;;; ── Pattern: single-field-struct ────────────────────────────────────────────
;;
;; Collapses a single-field keyed struct literal onto one line:
;;   TypeName{
;;       Field: value
;;   }
;; Becomes:  TypeName{ value }
;;
;; Two overlays:
;;   ov1: literal_value_start .. value_start  →  "{ "
;;   ov2: value_end .. literal_value_end      →  " }"
;;
;; Entry:  [zone-start zone-end lv-start value-start value-end lv-end ov1 ov2]
;;           0          1        2        3           4         5      6   7

(defvar-local pedregal-sugar--single-field-struct nil)
(defvar-local pedregal-sugar--single-field-struct-revealed nil)

(defun pedregal-sugar--scan-single-field-struct (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "composite_literal")
          (let ((lv (treesit-node-child-by-field-name node "body")))
            (when lv
              (let* ((named-kids (let (acc)
                                   (dotimes (i (treesit-node-child-count lv t))
                                     (push (treesit-node-child lv i t) acc))
                                   (nreverse acc)))
                     (ke-kids (cl-remove-if-not
                               (lambda (c) (string= (treesit-node-type c) "keyed_element"))
                               named-kids)))
                (when (= (length ke-kids) 1)
                  (push (cons node (car ke-kids)) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--single-field-struct-make-ovs (lv-start value-start value-end lv-end)
  (let ((ov1 (make-overlay lv-start value-start nil t nil))
        (ov2 (make-overlay value-end lv-end nil t nil)))
    (overlay-put ov1 'pedregal-sugar t)
    (overlay-put ov1 'display "{ ")
    (overlay-put ov1 'evaporate t)
    (overlay-put ov2 'pedregal-sugar t)
    (overlay-put ov2 'display " }")
    (overlay-put ov2 'evaporate t)
    (cons ov1 ov2)))

(defun pedregal-sugar--build-single-field-struct-entry (raw)
  (let* ((lit      (car raw))
         (ke       (cdr raw))
         (zs       (treesit-node-start lit))
         (ze       (treesit-node-end lit))
         (lv       (treesit-node-child-by-field-name lit "body"))
         (lv-start (treesit-node-start lv))
         (lv-end   (treesit-node-end lv))
         (n-ke     (treesit-node-child-count ke t))
         (val-node (when (> n-ke 0) (treesit-node-child ke (1- n-ke) t))))
    (when val-node
      (let* ((value-start (treesit-node-start val-node))
             (value-end   (treesit-node-end val-node))
             (ovs (pedregal-sugar--single-field-struct-make-ovs
                   lv-start value-start value-end lv-end)))
        (vector zs ze lv-start value-start value-end lv-end (car ovs) (cdr ovs))))))

(defun pedregal-sugar--rehide-single-field-struct (entry)
  (let ((ovs (pedregal-sugar--single-field-struct-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4) (aref entry 5))))
    (aset entry 6 (car ovs))
    (aset entry 7 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'single-field-struct
  :entries-var  'pedregal-sugar--single-field-struct
  :revealed-var 'pedregal-sugar--single-field-struct-revealed
  :scan-fn      #'pedregal-sugar--scan-single-field-struct
  :build-fn     #'pedregal-sugar--build-single-field-struct-entry
  :ov-indices   '(6 7)
  :rehide-fn    #'pedregal-sugar--rehide-single-field-struct))

;;; ── Pattern: iface-check ────────────────────────────────────────────────────
;;
;; Collapses:  var _ GetCourier = (*getCourierImpl)(nil)
;; Into:       _ GetCourier ✓
;;
;; Entry:  [zone-start zone-end display-str ov]
;;           0          1        2           3

(defvar-local pedregal-sugar--iface-check nil)
(defvar-local pedregal-sugar--iface-check-revealed nil)

(defun pedregal-sugar--iface-check-val-p (val)
  "Return non-nil if VAL is (*Impl)(nil) or (*Impl)(nil).Method.
tree-sitter parses (*Impl)(nil) as call_expression — function is a
parenthesized_expression wrapping a unary_expression (*Impl), argument is nil."
  (let ((call (cond
               ((string= (treesit-node-type val) "call_expression") val)
               ((string= (treesit-node-type val) "selector_expression")
                (treesit-node-child-by-field-name val "operand")))))
    (when (and call (string= (treesit-node-type call) "call_expression"))
      (let ((fn   (treesit-node-child-by-field-name call "function"))
            (args (treesit-node-child-by-field-name call "arguments")))
        (and fn args
             (string= (treesit-node-type fn) "parenthesized_expression")
             (let ((inner (car (treesit-node-children fn t))))
               (and inner (string= (treesit-node-type inner) "unary_expression")))
             (let ((arg-kids (treesit-node-children args t)))
               (and (= (length arg-kids) 1)
                    (pedregal-sugar--nil-node-p (car arg-kids)))))))))

(defun pedregal-sugar--iface-check-impl-name (actual-val)
  "Extract the impl type name from (*Impl)(nil) or (*Impl)(nil).Method."
  (let ((call (cond
               ((string= (treesit-node-type actual-val) "call_expression") actual-val)
               ((string= (treesit-node-type actual-val) "selector_expression")
                (treesit-node-child-by-field-name actual-val "operand")))))
    (when call
      (let* ((fn    (treesit-node-child-by-field-name call "function"))
             (inner (when fn (car (treesit-node-children fn t)))))
        (when (and inner (string= (treesit-node-type inner) "unary_expression"))
          (let ((operand (treesit-node-child-by-field-name inner "operand")))
            (when operand (pedregal-sugar--node-text operand))))))))

(defun pedregal-sugar--scan-iface-check (root)
  "Scan for `var _ Interface = (*Impl)(nil)' interface compliance checks."
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "var_declaration")
          (let ((specs (pedregal-sugar--node-children node)))
            (when (= (length specs) 1)
              (let* ((spec  (car specs))
                     (name  (treesit-node-child-by-field-name spec "name"))
                     (iface (treesit-node-child-by-field-name spec "type"))
                     (val   (treesit-node-child-by-field-name spec "value")))
                (let ((actual-val
                       (if (and val (string= (treesit-node-type val) "expression_list"))
                           (car (pedregal-sugar--node-children val))
                         val)))
                  (when (and name iface actual-val
                             (string= (pedregal-sugar--node-text name) "_")
                             (pedregal-sugar--iface-check-val-p actual-val))
                    (push (list node iface (pedregal-sugar--iface-check-impl-name actual-val))
                          result)))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--iface-check-make-display (iface-text impl-name)
  (concat (propertize (or impl-name "_") 'face 'font-lock-type-face)
          " implements "
          (propertize iface-text 'face 'font-lock-type-face)
          (propertize " ✓" 'face '(:family "TX-02" :inherit default))))

(defun pedregal-sugar--build-iface-check-entry (raw)
  (let* ((decl       (nth 0 raw))
         (iface-node (nth 1 raw))
         (impl-name  (nth 2 raw))
         (ss         (treesit-node-start decl))
         (se         (treesit-node-end decl))
         (disp       (pedregal-sugar--iface-check-make-display
                      (pedregal-sugar--node-text iface-node) impl-name))
         (ov         (make-overlay ss se nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display disp)
    (overlay-put ov 'evaporate t)
    (vector ss se disp ov)))

(defun pedregal-sugar--rehide-iface-check (entry)
  (let ((ov (make-overlay (aref entry 0) (aref entry 1) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (aref entry 2))
    (overlay-put ov 'evaporate t)
    (aset entry 3 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'iface-check
  :entries-var  'pedregal-sugar--iface-check
  :revealed-var 'pedregal-sugar--iface-check-revealed
  :scan-fn      #'pedregal-sugar--scan-iface-check
  :build-fn     #'pedregal-sugar--build-iface-check-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-iface-check))

;;; ── Pattern: hide-curlies ───────────────────────────────────────────────────
;;
;; Hides { and } around if/for/else blocks with ≤ 5 statements.
;; The space before { is also hidden so the line doesn't end with trailing space.
;;
;; Entry:  [zone-start zone-end open-start open-end close-start close-end ov-open ov-close]
;;           0          1        2          3         4           5          6       7

(defvar-local pedregal-sugar--hide-curlies nil)
(defvar-local pedregal-sugar--hide-curlies-revealed nil)

(defconst pedregal-sugar--curly-max-stmts 5)

(defun pedregal-sugar--scan-hide-curlies-block (block result-cell)
  "Push block BLOCK into RESULT-CELL if it qualifies (≤ max stmts)."
  (when (and block
             (string= (treesit-node-type block) "block")
             (<= (treesit-node-child-count block t) pedregal-sugar--curly-max-stmts))
    (setcar result-cell (cons block (car result-cell)))))

(defun pedregal-sugar--scan-hide-curlies (root)
  (let ((cell (list nil)) (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (cond
         ((string= type "if_statement")
          (pedregal-sugar--scan-hide-curlies-block
           (treesit-node-child-by-field-name node "consequence") cell)
          (let ((alt (treesit-node-child-by-field-name node "alternative")))
            (when (and alt (string= (treesit-node-type alt) "block"))
              ;; else { ... } — alternative is the block directly
              (pedregal-sugar--scan-hide-curlies-block alt cell))))
         ((string= type "for_statement")
          (pedregal-sugar--scan-hide-curlies-block
           (treesit-node-child-by-field-name node "body") cell)))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    (car cell)))

(defun pedregal-sugar--curlies-positions (block)
  "Return (open-start open-end close-start close-end) for BLOCK's braces."
  (let* ((n           (treesit-node-child-count block nil))
         (open-node   (treesit-node-child block 0 nil))
         (close-node  (treesit-node-child block (1- n) nil))
         (open-start  (treesit-node-start open-node))
         (open-end    (treesit-node-end   open-node))
         (close-start (treesit-node-start close-node))
         (close-end   (treesit-node-end   close-node)))
    (list open-start open-end close-start close-end)))

(defun pedregal-sugar--hide-curlies-make-ovs (open-start open-end close-start close-end)
  ;; Hide " {" — include the space before the brace.
  ;; For "}", if it's the only thing on its line, collapse the whole line by
  ;; also hiding the preceding newline and indentation.
  (let* ((ov-open  (pedregal-sugar--make-invis-ov (1- open-start) open-end))
         (ov-close (save-excursion
                     (goto-char close-start)
                     (let ((line-start (line-beginning-position))
                           (line-end   (line-end-position)))
                       (if (and (string-match-p
                                 "\\`[ \t]*\\'"
                                 (buffer-substring-no-properties line-start close-start))
                                (string-match-p
                                 "\\`[ \t]*\\'"
                                 (buffer-substring-no-properties close-end line-end)))
                           ;; sole } on line: hide preceding \n + indent + }
                           (pedregal-sugar--make-invis-ov (1- line-start) close-end)
                         ;; something else on line (e.g. "} else {"): hide } and any trailing space
                         (pedregal-sugar--make-invis-ov
                          close-start
                          (if (eq (char-after close-end) ?\s)
                              (1+ close-end)
                            close-end)))))))
    (cons ov-open ov-close)))

(defun pedregal-sugar--build-hide-curlies-entry (block)
  (let* ((ss   (treesit-node-start block))
         (se   (treesit-node-end   block))
         (pos  (pedregal-sugar--curlies-positions block))
         (ovs  (pedregal-sugar--hide-curlies-make-ovs
                (nth 0 pos) (nth 1 pos) (nth 2 pos) (nth 3 pos))))
    (vector ss se (nth 0 pos) (nth 1 pos) (nth 2 pos) (nth 3 pos)
            (car ovs) (cdr ovs))))

(defun pedregal-sugar--rehide-hide-curlies (entry)
  (let ((ovs (pedregal-sugar--hide-curlies-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4) (aref entry 5))))
    (aset entry 6 (car ovs))
    (aset entry 7 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'hide-curlies
  :entries-var  'pedregal-sugar--hide-curlies
  :revealed-var 'pedregal-sugar--hide-curlies-revealed
  :scan-fn      #'pedregal-sugar--scan-hide-curlies
  :build-fn     #'pedregal-sugar--build-hide-curlies-entry
  :ov-indices   '(6 7)
  :rehide-fn    #'pedregal-sugar--rehide-hide-curlies))

;;; ── Pattern: inline-body ────────────────────────────────────────────────────
;;
;; For single-statement if blocks, hides the \n+indent between { and the
;; statement, pulling the body onto the same line as the condition.
;; Works with hide-curlies which hides { and \n}:
;;   if x {           →   if x ↵ Value(resp)
;;       return Value(resp)
;;   }
;;
;; Entry:  [zone-start zone-end gap-start gap-end ov]
;;           0          1        2         3       4

(defvar-local pedregal-sugar--inline-body nil)
(defvar-local pedregal-sugar--inline-body-revealed nil)

(defun pedregal-sugar--scan-inline-body (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "if_statement")
          (let* ((body (treesit-node-child-by-field-name node "consequence"))
                 (alt  (treesit-node-child-by-field-name node "alternative")))
            (when (and body (not alt)
                       (string= (treesit-node-type body) "block")
                       (= (treesit-node-child-count body t) 1))
              (let* ((open-node (treesit-node-child body 0 nil))
                     (stmt-node (treesit-node-child body 0 t))
                     (gap-start (treesit-node-end open-node))
                     (gap-end   (treesit-node-start stmt-node)))
                (when (> gap-end gap-start)
                  (push (list node gap-start gap-end) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--inline-body-make-ov (gap-start gap-end)
  (let ((ov (make-overlay gap-start gap-end nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display " ")
    (overlay-put ov 'evaporate t)
    ov))

(defun pedregal-sugar--build-inline-body-entry (raw)
  (let* ((if-node   (nth 0 raw))
         (gap-start (nth 1 raw))
         (gap-end   (nth 2 raw))
         (zs        (treesit-node-start if-node))
         (ze        (treesit-node-end if-node)))
    (vector zs ze gap-start gap-end (pedregal-sugar--inline-body-make-ov gap-start gap-end))))

(defun pedregal-sugar--rehide-inline-body (entry)
  (aset entry 4 (pedregal-sugar--inline-body-make-ov (aref entry 2) (aref entry 3))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'inline-body
  :entries-var  'pedregal-sugar--inline-body
  :revealed-var 'pedregal-sugar--inline-body-revealed
  :scan-fn      #'pedregal-sugar--scan-inline-body
  :build-fn     #'pedregal-sugar--build-inline-body-entry
  :ov-indices   '(4)
  :rehide-fn    #'pedregal-sugar--rehide-inline-body))

;;; ── Pattern: call-prefix ────────────────────────────────────────────────────
;;
;; Collapses:  wevent.Add(ctx, …)   → event …
;;             log.Info(ctx, …)     → info …
;;             log.Warn(ctx, …)     → warn …
;;             log.Error(ctx, …)    → error …
;;             log.Debug(ctx, …)    → debug …
;;
;; Hides: "pkg.Fn(ctx, " (prefix) and ")" (close paren).
;; Dims remaining args by blending each font-lock color 20% toward the background.
;;
;; Entry:  [zone-start zone-end label prefix-end ov-prefix ov-close ov-dims]
;;           0          1        2     3          4         5        6 (list)

(defvar-local pedregal-sugar--call-prefix nil)
(defvar-local pedregal-sugar--call-prefix-revealed nil)

(defconst pedregal-sugar--call-prefix-map
  ;; Labels: leading space + PUA glyph + padding to match visual width + trailing space.
  ;; PUA glyphs count as 1 cell; padding fills remaining columns.
  ;; [INFO]/[WARN] = 6 cols → 4 padding; [ERROR]/[DEBUG] = 7 cols → 5 padding; //TRACE = 8 cols → 6 padding.
  `(("wevent.Add"   . ,(concat "       " (string #xE2E7) " ")) ; // TRACE  (8 cols)
    ("wevent.Error" . ,(concat "      " (string #xE2C0) " "))  ; [ERROR]  (7 cols)
    ("log.Info"     . ,(concat "     " (string #xE2C2) " "))   ; [INFO]   (6 cols)
    ("log.Warn"     . ,(concat "     " (string #xE2C3) " "))   ; [WARN]   (6 cols)
    ("log.Error"    . ,(concat "      " (string #xE2C0) " "))  ; [ERROR]  (7 cols)
    ("log.Debug"    . ,(concat "      " (string #xE2C1) " "))))

(defun pedregal-sugar--scan-call-prefix (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let* ((operand (treesit-node-child-by-field-name fn "operand"))
                     (field   (treesit-node-child-by-field-name fn "field"))
                     (op-text (when operand (pedregal-sugar--node-text operand)))
                     (fn-text (when field   (pedregal-sugar--node-text field)))
                     (label   (when (and op-text fn-text)
                                (cdr (assoc (concat op-text "." fn-text)
                                            pedregal-sugar--call-prefix-map)))))
                (when label
                  (let* ((args     (treesit-node-child-by-field-name node "arguments"))
                         (arg-kids (when args (pedregal-sugar--node-children args))))
                    (when (and (>= (length arg-kids) 2)
                               (string= (treesit-node-type (car arg-kids)) "identifier"))
                      (push (list node label (cdr arg-kids)) result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defconst pedregal-sugar--call-prefix-dim 0.67)

(defun pedregal-sugar--dim-region-ovs (start end)
  "Overlay each font-lock colored span in START..END blended toward background."
  (let ((bg  (face-attribute 'default :background nil t))
        (pos start)
        ovs)
    (while (< pos end)
      (let* ((face    (get-text-property pos 'face))
             (next    (next-single-property-change pos 'face nil end))
             (f       (when face (if (listp face) (car face) face)))
             (fg      (let ((c (when f (face-attribute f :foreground nil t))))
                        (if (stringp c) c (face-attribute 'default :foreground nil t))))
             (blended (when (stringp fg)
                        (pedregal-sugar--blend-hex fg bg pedregal-sugar--call-prefix-dim))))
        (when blended
          (let ((ov (make-overlay pos (or next end) nil t nil)))
            (overlay-put ov 'pedregal-sugar t)
            (overlay-put ov 'face `(:foreground ,blended))
            (overlay-put ov 'evaporate t)
            (push ov ovs)))
        (setq pos (or next end))))
    ovs))

(defun pedregal-sugar--call-prefix-make-ovs (cs ce label prefix-end second-arg-start second-arg-end is-string)
  (let* ((comment-fg (face-attribute 'font-lock-comment-face :foreground nil t))
         (badge-fg   (if (stringp comment-fg) comment-fg
                       (face-attribute 'default :foreground nil t)))
         (disp      (propertize label 'face `(:family "PragmataPro Liga" :foreground ,badge-fg)))
         (ov-prefix (make-overlay cs prefix-end nil t nil))
         (ov-close  (pedregal-sugar--make-invis-ov (1- ce) ce))
         ;; Hide commas between args; skip commas inside string literals via face check
         (comma-ovs (let (acc (pos prefix-end))
                      (while (< pos (1- ce))
                        (when (eq (char-after pos) ?,)
                          (let ((face (get-text-property pos 'face)))
                            (unless (or (eq face 'font-lock-string-face)
                                        (and (listp face) (memq 'font-lock-string-face face)))
                              (push (pedregal-sugar--make-invis-ov pos (1+ pos)) acc))))
                        (setq pos (1+ pos)))
                      acc))
         (quote-ovs (let (acc (pos prefix-end))
                      (while (< pos (1- ce))
                        (when (eq (char-after pos) ?\")
                          (let ((face (get-text-property pos 'face)))
                            (when (or (eq face 'font-lock-string-face)
                                      (and (listp face) (memq 'font-lock-string-face face)))
                              (push (pedregal-sugar--make-invis-ov pos (1+ pos)) acc))))
                        (setq pos (1+ pos)))
                      acc))
         (ov-dims   (append
                     comma-ovs
                     quote-ovs
                     (pedregal-sugar--dim-region-ovs prefix-end (1- ce)))))
    (overlay-put ov-prefix 'pedregal-sugar t)
    (overlay-put ov-prefix 'display disp)
    (overlay-put ov-prefix 'evaporate t)
    (list ov-prefix ov-close ov-dims)))

;; Entry also stores: second-arg-start second-arg-end is-string
;;   7                8                9
(defun pedregal-sugar--build-call-prefix-entry (raw)
  (let* ((call      (nth 0 raw))
         (label     (nth 1 raw))
         (rest-args (nth 2 raw))          ; all args after ctx
         (second-arg (car rest-args))
         (cs         (treesit-node-start call))
         (ce         (treesit-node-end call))
         (prefix-end (treesit-node-start second-arg))
         (sa-start   (treesit-node-start second-arg))
         (sa-end     (treesit-node-end second-arg))
         (is-string  (string= (treesit-node-type second-arg) "interpreted_string_literal"))
         (ovs        (pedregal-sugar--call-prefix-make-ovs
                      cs ce label prefix-end sa-start sa-end is-string))
         (ov-dims    (nth 2 ovs)))
    (vector cs ce label prefix-end (nth 0 ovs) (nth 1 ovs) ov-dims
            sa-start sa-end is-string)))

(defun pedregal-sugar--rehide-call-prefix (entry)
  (let ((ovs (pedregal-sugar--call-prefix-make-ovs
              (aref entry 0) (aref entry 1) (aref entry 2) (aref entry 3)
              (aref entry 7) (aref entry 8) (aref entry 9))))
    (aset entry 4 (nth 0 ovs))
    (aset entry 5 (nth 1 ovs))
    (aset entry 6 (nth 2 ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'call-prefix
  :entries-var  'pedregal-sugar--call-prefix
  :revealed-var 'pedregal-sugar--call-prefix-revealed
  :scan-fn      #'pedregal-sugar--scan-call-prefix
  :build-fn     #'pedregal-sugar--build-call-prefix-entry
  :ov-indices   '(4 5 6)
  :rehide-fn    #'pedregal-sugar--rehide-call-prefix))

;;; ── Pattern: getter-call ────────────────────────────────────────────────────
;;
;; Collapses:  x.GetFoo()  → x.Foo
;;
;; Hides "Get" at the start of the method name and "()" at the end.
;;
;; Entry:  [zone-start zone-end get-start get-end paren-start paren-end ov-get ov-parens]
;;           0          1        2         3        4           5          6      7

(defvar-local pedregal-sugar--getter-call nil)
(defvar-local pedregal-sugar--getter-call-revealed nil)

(defun pedregal-sugar--scan-getter-call (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let* ((fn     (treesit-node-child-by-field-name node "function"))
                 (args   (treesit-node-child-by-field-name node "arguments")))
            (when (and fn args
                       (string= (treesit-node-type fn) "selector_expression")
                       ;; No arguments — just ()
                       (= (treesit-node-child-count args t) 0))
              (let* ((field    (treesit-node-child-by-field-name fn "field"))
                     (fn-text  (when field (pedregal-sugar--node-text field))))
                (when (and fn-text
                           (> (length fn-text) 3)
                           (string-prefix-p "Get" fn-text)
                           ;; Fourth char must be uppercase — e.g. GetFoo not Getter
                           (let ((c (aref fn-text 3)))
                             (and (>= c ?A) (<= c ?Z))))
                  (push (cons node field) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-getter-call-entry (raw)
  (let* ((call        (car raw))
         (field       (cdr raw))
         (cs          (treesit-node-start call))
         (ce          (treesit-node-end call))
         (field-start (treesit-node-start field))
         (get-start   field-start)
         (get-end     (+ field-start 3))      ; hide "Get"
         (paren-start (- ce 2))               ; hide "()"
         (paren-end   ce)
         (ov-get    (pedregal-sugar--make-invis-ov get-start get-end))
         (ov-parens (pedregal-sugar--make-invis-ov paren-start paren-end)))
    (vector cs ce get-start get-end paren-start paren-end ov-get ov-parens)))

(defun pedregal-sugar--rehide-getter-call (entry)
  (aset entry 6 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3)))
  (aset entry 7 (pedregal-sugar--make-invis-ov (aref entry 4) (aref entry 5))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'getter-call
  :entries-var  'pedregal-sugar--getter-call
  :revealed-var 'pedregal-sugar--getter-call-revealed
  :scan-fn      #'pedregal-sugar--scan-getter-call
  :build-fn     #'pedregal-sugar--build-getter-call-entry
  :ov-indices   '(6 7)
  :rehide-fn    #'pedregal-sugar--rehide-getter-call))

;;; ── Pattern: for-range ─────────────────────────────────────────────────────
;;
;; Collapses:  for _, x := range slice  →  x in slice
;;
;; Hides "for _, " prefix; replaces " := range " with " in ".
;;
;; Entry:  [zone-start zone-end for-start sv-start sv-end right-start ov-prefix ov-range]
;;           0          1        2         3        4       5           6         7

(defvar-local pedregal-sugar--for-range nil)
(defvar-local pedregal-sugar--for-range-revealed nil)

(defun pedregal-sugar--scan-for-range (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "for_statement")
          (let ((rc (cl-find-if (lambda (c)
                                  (string= (treesit-node-type c) "range_clause"))
                                (pedregal-sugar--node-children node))))
            (when rc
              (let* ((left  (treesit-node-child-by-field-name rc "left"))
                     (right (treesit-node-child-by-field-name rc "right")))
                (when (and left right (string= (treesit-node-type left) "expression_list"))
                  (let* ((kids      (pedregal-sugar--node-children left))
                         (first-kid (car kids))
                         (rest-kids (cdr kids)))
                    (when (and first-kid rest-kids
                               (or (string= (treesit-node-type first-kid) "blank_identifier")
                                   (string= (pedregal-sugar--node-text first-kid) "_")))
                      (push (list node (car rest-kids) right) result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--for-range-make-ovs (for-start sv-start sv-end right-start)
  (let ((ov-prefix (let ((ov (make-overlay for-start sv-start nil t nil)))
                     (overlay-put ov 'pedregal-sugar t)
                     (overlay-put ov 'display "for ")
                     (overlay-put ov 'evaporate t)
                     ov))
        (ov-range  (make-overlay sv-end right-start nil t nil)))
    (overlay-put ov-range 'pedregal-sugar t)
    (overlay-put ov-range 'display " in ")
    (overlay-put ov-range 'evaporate t)
    (cons ov-prefix ov-range)))

(defun pedregal-sugar--build-for-range-entry (raw)
  (let* ((stmt       (nth 0 raw))
         (sv-node    (nth 1 raw))
         (right-node (nth 2 raw))
         (for-start  (treesit-node-start stmt))
         (for-end    (treesit-node-end stmt))
         (sv-start   (treesit-node-start sv-node))
         (sv-end     (treesit-node-end sv-node))
         (right-start (treesit-node-start right-node))
         (ovs (pedregal-sugar--for-range-make-ovs for-start sv-start sv-end right-start)))
    (vector for-start for-end for-start sv-start sv-end right-start
            (car ovs) (cdr ovs))))

(defun pedregal-sugar--rehide-for-range (entry)
  (let ((ovs (pedregal-sugar--for-range-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4) (aref entry 5))))
    (aset entry 6 (car ovs))
    (aset entry 7 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'for-range
  :entries-var  'pedregal-sugar--for-range
  :revealed-var 'pedregal-sugar--for-range-revealed
  :scan-fn      #'pedregal-sugar--scan-for-range
  :build-fn     #'pedregal-sugar--build-for-range-entry
  :ov-indices   '(6 7)
  :rehide-fn    #'pedregal-sugar--rehide-for-range))

;;; ── Pattern: eq-nil ─────────────────────────────────────────────────────────
;;
;; Collapses:  x == nil  →  ~~x~~
;;   ov-x:    strikethrough face over x (x-start..x-end = op-start)
;;   ov-rest: invisible over " == nil" (op-start..nil-end)
;;
;; Entry:  [zone-start zone-end x-start x-end nil-end ov-x ov-rest]
;;           0          1        2       3     4       5    6

(defvar-local pedregal-sugar--eq-nil nil)
(defvar-local pedregal-sugar--eq-nil-revealed nil)

(defun pedregal-sugar--scan-eq-nil (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "binary_expression")
          (let* ((op    (treesit-node-child-by-field-name node "operator"))
                 (left  (treesit-node-child-by-field-name node "left"))
                 (right (treesit-node-child-by-field-name node "right")))
            (when (and op left right
                       (string= (pedregal-sugar--node-text op) "==")
                       (pedregal-sugar--nil-node-p right))
              (push (list node
                          (treesit-node-start left)
                          (treesit-node-end left)
                          (treesit-node-end node))
                    result))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--eq-nil-make-ovs (x-start x-end nil-end)
  (let ((ov-x    (let ((ov (make-overlay x-start x-end nil t nil)))
                   (overlay-put ov 'pedregal-sugar t)
                   (overlay-put ov 'face '(:strike-through t))
                   (overlay-put ov 'evaporate t)
                   ov))
        (ov-rest (pedregal-sugar--make-invis-ov x-end nil-end)))
    (cons ov-x ov-rest)))

(defun pedregal-sugar--build-eq-nil-entry (raw)
  (let* ((node    (nth 0 raw))
         (x-start (nth 1 raw))
         (x-end   (nth 2 raw))
         (nil-end (nth 3 raw))
         (ss      (treesit-node-start node))
         (se      (treesit-node-end node))
         (ovs     (pedregal-sugar--eq-nil-make-ovs x-start x-end nil-end)))
    (vector ss se x-start x-end nil-end (car ovs) (cdr ovs))))

(defun pedregal-sugar--rehide-eq-nil (entry)
  (let ((ovs (pedregal-sugar--eq-nil-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4))))
    (aset entry 5 (car ovs))
    (aset entry 6 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'eq-nil
  :entries-var  'pedregal-sugar--eq-nil
  :revealed-var 'pedregal-sugar--eq-nil-revealed
  :scan-fn      #'pedregal-sugar--scan-eq-nil
  :build-fn     #'pedregal-sugar--build-eq-nil-entry
  :ov-indices   '(5 6)
  :rehide-fn    #'pedregal-sugar--rehide-eq-nil))

;;; ── Pattern: await-in ───────────────────────────────────────────────────────
;;
;; Collapses:  expr.AwaitIn(scope)  →  expr↻
;;
;; Entry:  [zone-start zone-end dot-start ov]
;;           0          1        2         3

(defvar-local pedregal-sugar--await-in nil)
(defvar-local pedregal-sugar--await-in-revealed nil)

(defun pedregal-sugar--scan-await-in (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let ((field (treesit-node-child-by-field-name fn "field")))
                (when (and field (string= (pedregal-sugar--node-text field) "AwaitIn"))
                  (push node result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--await-in-make-ov (dot-start ze)
  (let ((ov (make-overlay dot-start ze nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (propertize " 󱫍" 'face 'pedregal-sugar-muted-face))
    (overlay-put ov 'evaporate t)
    ov))

(defun pedregal-sugar--build-await-in-entry (node)
  (let* ((fn        (treesit-node-child-by-field-name node "function"))
         (operand   (treesit-node-child-by-field-name fn "operand"))
         (zs        (treesit-node-start node))
         (ze        (treesit-node-end node))
         (dot-start (treesit-node-end operand)))
    (vector zs ze dot-start (pedregal-sugar--await-in-make-ov dot-start ze))))

(defun pedregal-sugar--rehide-await-in (entry)
  (aset entry 3 (pedregal-sugar--await-in-make-ov (aref entry 2) (aref entry 1))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'await-in
  :entries-var  'pedregal-sugar--await-in
  :revealed-var 'pedregal-sugar--await-in-revealed
  :scan-fn      #'pedregal-sugar--scan-await-in
  :build-fn     #'pedregal-sugar--build-await-in-entry
  :ov-indices   '(3)
  :rehide-fn    #'pedregal-sugar--rehide-await-in))

;;; ── Pattern: func-literal ───────────────────────────────────────────────────
;;
;; Collapses:  func(...)  →  λ(...)   (anonymous functions only)
;;
;; Entry:  [zone-start zone-end func-end ov]
;;           0          1        2       3

(defvar-local pedregal-sugar--func-literal nil)
(defvar-local pedregal-sugar--func-literal-revealed nil)

(defun pedregal-sugar--scan-func-literal (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "func_literal")
          (push node result))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

;; Entry:  [zone-start zone-end func-start func-end gap-start gap-end ov-func ov-gap param-type-ovs]
;;           0          1        2          3         4          5        6       7      8
;; gap-start/end are nil when no result type; ov-gap and param-type-ovs may be nil/empty.

(defun pedregal-sugar--func-literal-make-ovs (func-start func-end gap-start gap-end)
  (let ((ov-func (pedregal-sugar--make-invis-ov func-start func-end))
        (ov-gap  (when (and gap-start gap-end (< gap-start gap-end))
                   (let ((ov (make-overlay gap-start gap-end nil t nil)))
                     (overlay-put ov 'pedregal-sugar t)
                     (overlay-put ov 'display " -> ")
                     (overlay-put ov 'evaporate t)
                     ov))))
    (cons ov-func ov-gap)))

(defun pedregal-sugar--func-literal-param-type-ovs (params)
  "Return invisible overlays hiding each ` type' in PARAMS' parameter_declarations."
  (let (ovs)
    (when params
      (let ((count (treesit-node-child-count params nil)))
        (dotimes (i count)
          (let ((pd (treesit-node-child params i nil)))
            (when (and pd (string= (treesit-node-type pd) "parameter_declaration"))
              (let* ((type-node  (treesit-node-child-by-field-name pd "type"))
                     ;; All named children that end before the type starts are name ids
                     (type-start (when type-node (treesit-node-start type-node)))
                     (names      (when type-node
                                   (seq-filter
                                    (lambda (c) (< (treesit-node-end c) type-start))
                                    (pedregal-sugar--node-children pd)))))
                (when (and type-node names)
                  ;; Hide " TypeName" — the space before type-start through type-end
                  (push (pedregal-sugar--make-invis-ov
                         (1- type-start)
                         (treesit-node-end type-node))
                        ovs))))))))
    (nreverse ovs)))

(defun pedregal-sugar--build-func-literal-entry (node)
  (let* ((ss         (treesit-node-start node))
         (se         (treesit-node-end node))
         (kw         (treesit-node-child node 0 nil))
         (func-start (treesit-node-start kw))
         (func-end   (treesit-node-end kw))
         (params     (treesit-node-child-by-field-name node "parameters"))
         (result     (treesit-node-child-by-field-name node "result"))
         (gap-start  (when (and params result) (treesit-node-end params)))
         (gap-end    (when (and params result) (treesit-node-start result)))
         (ovs        (pedregal-sugar--func-literal-make-ovs
                      func-start func-end gap-start gap-end))
         (pt-ovs     (pedregal-sugar--func-literal-param-type-ovs params)))
    (vector ss se func-start func-end gap-start gap-end (car ovs) (cdr ovs) pt-ovs)))

(defun pedregal-sugar--rehide-func-literal (entry)
  (let ((ovs (pedregal-sugar--func-literal-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4) (aref entry 5))))
    (aset entry 6 (car ovs))
    (aset entry 7 (cdr ovs)))
  ;; Re-find the func_literal node by walking up from the func keyword position
  (let* ((kw-node (treesit-node-at (aref entry 2) 'go))
         (fl-node (treesit-parent-until kw-node
                                        (lambda (n)
                                          (string= (treesit-node-type n) "func_literal"))))
         (params  (when fl-node (treesit-node-child-by-field-name fl-node "parameters"))))
    (aset entry 8 (pedregal-sugar--func-literal-param-type-ovs params))))

;; func-literal pattern disabled — uncomment to re-enable
;; (pedregal-sugar-register-pattern
;;  (pedregal-sugar--make-pattern
;;   :name         'func-literal
;;   :entries-var  'pedregal-sugar--func-literal
;;   :revealed-var 'pedregal-sugar--func-literal-revealed
;;   :scan-fn      #'pedregal-sugar--scan-func-literal
;;   :build-fn     #'pedregal-sugar--build-func-literal-entry
;;   :ov-indices   '(6 7 8)
;;   :rehide-fn    #'pedregal-sugar--rehide-func-literal))

;;; ── Pattern: ctx-arg ────────────────────────────────────────────────────────
;;
;; Hides `ctx' wherever it appears as a function argument:
;;   f(ctx, a, b)  →  f(a, b)
;;   f(ctx)        →  f()
;;
;; Zone is the argument_list so any cursor position in the args reveals it.
;;
;; Entry:  [zone-start zone-end ctx-start hide-end ov]
;;           0          1        2         3        4

(defvar-local pedregal-sugar--ctx-arg nil)
(defvar-local pedregal-sugar--ctx-arg-revealed nil)

(defun pedregal-sugar--scan-ctx-arg (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "argument_list")
          (let* ((named-kids (let (acc)
                               (dotimes (i (treesit-node-child-count node nil))
                                 (let ((c (treesit-node-child node i nil)))
                                   (when (treesit-node-named c)
                                     (push c acc))))
                               (nreverse acc))))
            (let ((remaining named-kids))
              (while remaining
                (let ((kid (car remaining)))
                  (when (and (string= (treesit-node-type kid) "identifier")
                             (string= (pedregal-sugar--node-text kid) "ctx"))
                    (let* ((next     (cadr remaining))
                           (hide-end (if next
                                         (treesit-node-start next)
                                       (treesit-node-end kid))))
                      (push (list node kid hide-end) result))))
                (setq remaining (cdr remaining))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-ctx-arg-entry (raw)
  (let* ((al        (nth 0 raw))
         (ctx-node  (nth 1 raw))
         (hide-end  (nth 2 raw))
         (zs        (treesit-node-start al))
         (ze        (treesit-node-end al))
         (ctx-start (treesit-node-start ctx-node)))
    (vector zs ze ctx-start hide-end (pedregal-sugar--make-invis-ov ctx-start hide-end))))

(defun pedregal-sugar--rehide-ctx-arg (entry)
  (aset entry 4 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'ctx-arg
  :entries-var  'pedregal-sugar--ctx-arg
  :revealed-var 'pedregal-sugar--ctx-arg-revealed
  :scan-fn      #'pedregal-sugar--scan-ctx-arg
  :build-fn     #'pedregal-sugar--build-ctx-arg-entry
  :ov-indices   '(4)
  :rehide-fn    #'pedregal-sugar--rehide-ctx-arg))

;;; ── Pattern: ne-nil ─────────────────────────────────────────────────────────
;;
;; Collapses:  x != nil  →  x   (hides " != nil", mirrors eq-nil)
;;
;; Entry:  [zone-start zone-end op-start nil-end ov]
;;           0          1        2        3       4

(defvar-local pedregal-sugar--ne-nil nil)
(defvar-local pedregal-sugar--ne-nil-revealed nil)

(defun pedregal-sugar--scan-ne-nil (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "binary_expression")
          (let* ((op    (treesit-node-child-by-field-name node "operator"))
                 (left  (treesit-node-child-by-field-name node "left"))
                 (right (treesit-node-child-by-field-name node "right")))
            (when (and op left right
                       (string= (pedregal-sugar--node-text op) "!="))
              (cond
               ((pedregal-sugar--nil-node-p right)
                (push (cons (treesit-node-end left) (treesit-node-end node)) result))
               ((pedregal-sugar--nil-node-p left)
                (push (cons (treesit-node-end right) (treesit-node-end node)) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--build-ne-nil-entry (raw)
  (let* ((op-start (car raw))
         (nil-end  (cdr raw))
         (ov       (pedregal-sugar--make-invis-ov op-start nil-end)))
    (vector op-start nil-end op-start nil-end ov)))

(defun pedregal-sugar--rehide-ne-nil (entry)
  (aset entry 4 (pedregal-sugar--make-invis-ov (aref entry 2) (aref entry 3))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'ne-nil
  :entries-var  'pedregal-sugar--ne-nil
  :revealed-var 'pedregal-sugar--ne-nil-revealed
  :scan-fn      #'pedregal-sugar--scan-ne-nil
  :build-fn     #'pedregal-sugar--build-ne-nil-entry
  :ov-indices   '(4)
  :rehide-fn    #'pedregal-sugar--rehide-ne-nil))

;;; ── Pattern: make-slice ─────────────────────────────────────────────────────
;;
;; Collapses:  make([]T, 0)     →  []T{}
;;             make([]T, 0, n)  →  []T{}
;;
;; ov1: invisible  make-start..slice-start   hides "make("
;; ov2: display{}  slice-end..call-end       hides ", 0)" or ", 0, n)", shows "{}"
;;
;; Entry:  [zone-start zone-end make-start slice-start slice-end ov1 ov2]
;;           0          1        2          3           4         5   6

(defvar-local pedregal-sugar--make-slice nil)
(defvar-local pedregal-sugar--make-slice-revealed nil)

(defun pedregal-sugar--scan-make-slice (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn
                       (string= (treesit-node-type fn) "identifier")
                       (string= (pedregal-sugar--node-text fn) "make"))
              (let* ((args     (treesit-node-child-by-field-name node "arguments"))
                     (arg-kids (when args (pedregal-sugar--node-children args))))
                (when (and (>= (length arg-kids) 2)
                           (string= (treesit-node-type (car arg-kids)) "slice_type")
                           (string= (pedregal-sugar--node-text (cadr arg-kids)) "0"))
                  (push (cons node (car arg-kids)) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--make-slice-make-ovs (make-start slice-start slice-end call-end)
  (let ((ov1 (pedregal-sugar--make-invis-ov make-start slice-start))
        (ov2 (make-overlay slice-end call-end nil t nil)))
    (overlay-put ov2 'pedregal-sugar t)
    (overlay-put ov2 'display "{}")
    (overlay-put ov2 'evaporate t)
    (cons ov1 ov2)))

(defun pedregal-sugar--build-make-slice-entry (raw)
  (let* ((call        (car raw))
         (slice-node  (cdr raw))
         (fn          (treesit-node-child-by-field-name call "function"))
         (zs          (treesit-node-start call))
         (ze          (treesit-node-end call))
         (make-start  (treesit-node-start fn))
         (slice-start (treesit-node-start slice-node))
         (slice-end   (treesit-node-end slice-node))
         (ovs (pedregal-sugar--make-slice-make-ovs make-start slice-start slice-end ze)))
    (vector zs ze make-start slice-start slice-end (car ovs) (cdr ovs))))

(defun pedregal-sugar--rehide-make-slice (entry)
  (let ((ovs (pedregal-sugar--make-slice-make-ovs
              (aref entry 2) (aref entry 3) (aref entry 4) (aref entry 1))))
    (aset entry 5 (car ovs))
    (aset entry 6 (cdr ovs))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'make-slice
  :entries-var  'pedregal-sugar--make-slice
  :revealed-var 'pedregal-sugar--make-slice-revealed
  :scan-fn      #'pedregal-sugar--scan-make-slice
  :build-fn     #'pedregal-sugar--build-make-slice-entry
  :ov-indices   '(5 6)
  :rehide-fn    #'pedregal-sugar--rehide-make-slice))

;;; ── Pattern: flat-map-value ────────────────────────────────────────────────
;;
;; Collapses a return future.FlatMapValue/MapValue call into do-notation:
;;
;;   return future.FlatMapValue(ctx, EXPR,
;;       func(ctx context.Context, sp TYPE) RetType {
;;           STMT1
;;           STMT2
;;       })
;;
;; Renders as:
;;
;;   sp <- EXPR
;;   STMT1
;;   STMT2
;;
;; Only fires when the call is the sole return value of a return_statement.
;; Also handles MapValue, FlatMapResult, MapResult.
;;
;; Entry:  [zone-start zone-end ret-start expr-start expr-end block-start block-end last-stmt-end call-end var-text ov-prefix ov-func-sig ov-adjustments]
;;           0          1        2         3           4        5           6         7             8        9         10        11          12 (list)

(defvar-local pedregal-sugar--flat-map-value nil)
(defvar-local pedregal-sugar--flat-map-value-revealed nil)

(defconst pedregal-sugar--flat-map-fns
  '("FlatMapValue" "MapValue" "FlatMapResult" "MapResult"))

(defun pedregal-sugar--flat-map-find-binding-stmt (call-node)
  "Return (decl lhs-ident) when CALL-NODE is the sole RHS of a short_var_declaration
with exactly one LHS identifier, else nil."
  (let* ((parent (treesit-node-parent call-node))
         (decl
          (cond
           ((and parent (string= (treesit-node-type parent) "short_var_declaration"))
            parent)
           ((and parent (string= (treesit-node-type parent) "expression_list"))
            (let* ((rhs-kids (pedregal-sugar--node-children parent))
                   (gp       (treesit-node-parent parent)))
              (when (and (= (length rhs-kids) 1)
                         gp (string= (treesit-node-type gp) "short_var_declaration"))
                gp))))))
    (when decl
      (let* ((lhs  (treesit-node-child-by-field-name decl "left"))
             (kids (when lhs (pedregal-sugar--node-children lhs))))
        (when (and kids (= (length kids) 1)
                   (string= (treesit-node-type (car kids)) "identifier"))
          (list decl (car kids)))))))

(defun pedregal-sugar--flat-map-find-return-stmt (call-node)
  "Return the enclosing return_statement if CALL-NODE is its sole return value, else nil."
  (let ((parent (treesit-node-parent call-node)))
    (cond
     ((and parent (string= (treesit-node-type parent) "return_statement"))
      parent)
     ((and parent (string= (treesit-node-type parent) "expression_list"))
      (let* ((el-named (pedregal-sugar--node-children parent))
             (gp       (treesit-node-parent parent)))
        (when (and (= (length el-named) 1)
                   gp (string= (treesit-node-type gp) "return_statement"))
          gp))))))

(defun pedregal-sugar--future-map-call-p (node)
  "Return non-nil when NODE is future.MapValue/FlatMapValue style call."
  (when (and node (string= (treesit-node-type node) "call_expression"))
    (let ((fn (treesit-node-child-by-field-name node "function")))
      (when (and fn (string= (treesit-node-type fn) "selector_expression"))
        (let* ((operand (treesit-node-child-by-field-name fn "operand"))
               (field   (treesit-node-child-by-field-name fn "field"))
               (op-text (when operand (pedregal-sugar--node-text operand)))
               (fn-text (when field (pedregal-sugar--node-text field))))
          (and (string= op-text "future")
               (member fn-text pedregal-sugar--flat-map-fns)))))))

(defun pedregal-sugar--future-map-value-param (func-node)
  "Return the value parameter identifier from FUNC-NODE's callback."
  (let* ((params (treesit-node-child-by-field-name func-node "parameters"))
         (param-kids (when params (pedregal-sugar--node-children params))))
    (when (= (length param-kids) 2)
      (cl-find-if
       (lambda (child)
         (and (string= (treesit-node-type child) "identifier")
              (not (member (pedregal-sugar--node-text child) '("ctx" "_")))))
       (pedregal-sugar--node-children (nth 1 param-kids))))))

(defun pedregal-sugar--scan-flat-map-value (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (and (string= type "call_expression")
                   (pedregal-sugar--future-map-call-p node))
          (let* ((args      (treesit-node-child-by-field-name node "arguments"))
                 (arg-kids  (when args (pedregal-sugar--node-children args)))
                 (ctx-node  (nth 0 arg-kids))
                 (expr-node (nth 1 arg-kids))
                 (func-node (nth 2 arg-kids)))
            (when (and (= (length arg-kids) 3)
                       ctx-node expr-node func-node
                       (string= (treesit-node-type ctx-node) "identifier")
                       (member (pedregal-sugar--node-text ctx-node) '("ctx" "_"))
                       (string= (treesit-node-type func-node) "func_literal"))
              (let* ((var-ident  (pedregal-sugar--future-map-value-param func-node))
                     (block      (treesit-node-child-by-field-name func-node "body"))
                     (ret-stmt   (pedregal-sugar--flat-map-find-return-stmt node))
                     (bind-info  (unless ret-stmt
                                   (pedregal-sugar--flat-map-find-binding-stmt node))))
                (cond
                 ((and var-ident block ret-stmt)
                  (push (list ret-stmt node expr-node var-ident block nil) result))
                 ((and var-ident block bind-info)
                  (push (list (nth 0 bind-info) node expr-node var-ident block t)
                        result)))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--flat-map-make-ovs (ret-start expr-start expr-end
                                           block-start block-node
                                           last-stmt-end call-end var-text
                                           &optional is-binding)
  (let* ((ov-prefix
          ;; Return case: keep `return ` visible, cover only `future.FlatMapValue(ctx, `.
          ;; Binding case: cover entire `NAME := future.FlatMapValue(ctx, ` from the start.
          (let ((ov (make-overlay (if is-binding ret-start (+ ret-start 7))
                                  expr-start nil t nil)))
            (overlay-put ov 'pedregal-sugar t)
            (overlay-put ov 'display
                         (concat var-text
                                 (propertize " <- " 'face 'pedregal-sugar-muted-face)))
            (overlay-put ov 'evaporate t)
            ov))
         ;; Hide `,\n\t\tfunc(ctx context.Context, sp TYPE) RetType {`
         (ov-func-sig (pedregal-sugar--make-invis-ov expr-end (1+ block-start)))
         ;; Hide extra leading tabs from each body statement down to the ret-start indent level
         (stmt-nodes (when block-node (pedregal-sugar--node-children block-node)))
         (ret-tabs   (pedregal-sugar--leading-tabs ret-start))
         (indent-ovs (delq nil
                           (mapcar (lambda (stmt)
                                     (let* ((start  (treesit-node-start stmt))
                                            (hide-n (- (pedregal-sugar--leading-tabs start) ret-tabs)))
                                       (when (and (> hide-n 0) (>= start hide-n))
                                         (pedregal-sugar--make-invis-ov (- start hide-n) start))))
                                   stmt-nodes)))
         ;; Replace `return ` with muted `pure ` on the last stmt when it's a plain
         ;; non-future return (any `return future.*` is already a monadic constructor)
         (ret-hide-ov
          (let ((last-s (car (last stmt-nodes))))
            (when (and last-s (string= (treesit-node-type last-s) "return_statement"))
              (let* ((s    (treesit-node-start last-s))
                     (text (buffer-substring-no-properties s (min (+ s 40) (point-max)))))
                (unless (string-prefix-p "return future." text)
                  (let ((ov (make-overlay s (+ s 7) nil t nil)))
                    (overlay-put ov 'pedregal-sugar t)
                    (overlay-put ov 'display (propertize "pure " 'face 'pedregal-sugar-muted-face))
                    (overlay-put ov 'evaporate t)
                    ov))))))
         ;; Hide `\n\t\t})` after the last statement
         (close-ov (when (and last-stmt-end (< last-stmt-end call-end))
                     (pedregal-sugar--make-invis-ov last-stmt-end call-end)))
         (adjustments (append indent-ovs
                              (when ret-hide-ov (list ret-hide-ov))
                              (when close-ov (list close-ov)))))
    (list ov-prefix ov-func-sig adjustments)))

(defun pedregal-sugar--build-flat-map-value-entry (raw)
  (let* ((context-stmt (nth 0 raw))
         (call-node    (nth 1 raw))
         (expr-node    (nth 2 raw))
         (var-ident    (nth 3 raw))
         (block-node   (nth 4 raw))
         (is-binding   (nth 5 raw))
         (zs           (treesit-node-start context-stmt))
         (ze           (treesit-node-end context-stmt))
         (expr-start   (treesit-node-start expr-node))
         (expr-end     (treesit-node-end expr-node))
         (block-start  (treesit-node-start block-node))
         (block-end    (treesit-node-end block-node))
         (stmt-nodes   (pedregal-sugar--node-children block-node))
         (last-stmt    (car (last stmt-nodes)))
         (last-stmt-end (when last-stmt (treesit-node-end last-stmt)))
         (call-end     (treesit-node-end call-node))
         (var-text     (pedregal-sugar--node-text var-ident))
         (ovs (pedregal-sugar--flat-map-make-ovs
               zs expr-start expr-end block-start block-node
               last-stmt-end call-end var-text is-binding)))
    ;; [zone-start zone-end ret-start expr-start expr-end block-start block-end last-stmt-end call-end var-text ov-prefix ov-func-sig ov-adjustments is-binding]
    ;;   0          1        2         3           4        5           6         7             8        9         10        11          12             13
    (vector zs ze zs expr-start expr-end block-start block-end
            last-stmt-end call-end var-text
            (nth 0 ovs) (nth 1 ovs) (nth 2 ovs) is-binding)))

(defun pedregal-sugar--rehide-flat-map-value (entry)
  (when (pedregal-sugar--go-parser-p)
    (let* ((block-start (aref entry 5))
           (block-node  (treesit-parent-until
                         (treesit-node-at block-start 'go)
                         (lambda (n) (string= (treesit-node-type n) "block"))))
           (ovs (when block-node
                  (pedregal-sugar--flat-map-make-ovs
                   (aref entry 2) (aref entry 3) (aref entry 4)
                   (aref entry 5) block-node
                   (aref entry 7) (aref entry 8) (aref entry 9)
                   (aref entry 13)))))
      (when ovs
        (aset entry 10 (nth 0 ovs))
        (aset entry 11 (nth 1 ovs))
        (aset entry 12 (nth 2 ovs))))))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'flat-map-value
  :entries-var  'pedregal-sugar--flat-map-value
  :revealed-var 'pedregal-sugar--flat-map-value-revealed
  :scan-fn      #'pedregal-sugar--scan-flat-map-value
  :build-fn     #'pedregal-sugar--build-flat-map-value-entry
  :ov-indices   '(10 11 12)
  :rehide-fn    #'pedregal-sugar--rehide-flat-map-value))

;;; ── Pattern: nil-chain ──────────────────────────────────────────────────────
;;
;; Collapses a nil-guard && chain in an if condition into optional-chaining:
;;
;;   if metadata != nil && metadata.GetVersion() != nil &&
;;      metadata.GetVersion().GetSnapshotTime() != nil {
;;       ...
;;   }
;;
;; Becomes:
;;
;;   if metadata?.Version?.SnapshotTime {
;;       ...
;;   }
;;
;; The condition must be a left-associative && chain where every leaf is
;; `X != nil' and the left operands form a prefix chain A, A.GetB(),
;; A.GetB().GetC(), ... — each step a zero-arg GetFoo() call on the previous
;; step's result. The body block is left untouched. Operands are matched by
;; source text rather than node identity, since tree-sitter gives each
;; occurrence of the repeated prefix its own distinct node.
;;
;; Entry:  [zone-start zone-end cond-start cond-end display-str ov]
;;           0          1        2          3        4           5

(defvar-local pedregal-sugar--nil-chain nil)
(defvar-local pedregal-sugar--nil-chain-revealed nil)

(defun pedregal-sugar--nil-chain-collect-leaves (node)
  "Collect the leaves of a left-associative && tree in NODE, left to right."
  (if (and (string= (treesit-node-type node) "binary_expression")
           (let ((op (treesit-node-child-by-field-name node "operator")))
             (and op (string= (pedregal-sugar--node-text op) "&&"))))
      (append (pedregal-sugar--nil-chain-collect-leaves
               (treesit-node-child-by-field-name node "left"))
              (pedregal-sugar--nil-chain-collect-leaves
               (treesit-node-child-by-field-name node "right")))
    (list node)))

(defun pedregal-sugar--nil-chain-leaf-left (leaf)
  "If LEAF is `X != nil' (right side nil), return the left operand X. Else nil."
  (when (string= (treesit-node-type leaf) "binary_expression")
    (let ((op    (treesit-node-child-by-field-name leaf "operator"))
          (left  (treesit-node-child-by-field-name leaf "left"))
          (right (treesit-node-child-by-field-name leaf "right")))
      (and op left right
           (string= (pedregal-sugar--node-text op) "!=")
           (pedregal-sugar--nil-node-p right)
           left))))

(defun pedregal-sugar--nil-chain-getter-field (call-node prev-left)
  "If CALL-NODE is a zero-arg GetFoo() whose operand matches PREV-LEFT by text,
return the stripped field name (Get prefix removed). Else nil."
  (and (string= (treesit-node-type call-node) "call_expression")
       (let ((fn   (treesit-node-child-by-field-name call-node "function"))
             (args (treesit-node-child-by-field-name call-node "arguments")))
         (and fn args
              (string= (treesit-node-type fn) "selector_expression")
              (= (treesit-node-child-count args t) 0)
              (let ((operand (treesit-node-child-by-field-name fn "operand"))
                    (field   (treesit-node-child-by-field-name fn "field")))
                (and operand field
                     (string= (pedregal-sugar--node-text operand)
                              (pedregal-sugar--node-text prev-left))
                     (let ((fn-text (pedregal-sugar--node-text field)))
                       (and (> (length fn-text) 3)
                            (string-prefix-p "Get" fn-text)
                            (let ((c (aref fn-text 3)))
                              (and (>= c ?A) (<= c ?Z)))
                            (substring fn-text 3)))))))))

(defun pedregal-sugar--nil-chain-parse (cond-node)
  "If COND-NODE is a valid nil-guard && chain, return (root-text . field-names).
Return nil otherwise. Requires at least two leaves so a lone X != nil is left
to the ne-nil pattern."
  (let ((leaves (pedregal-sugar--nil-chain-collect-leaves cond-node)))
    (when (>= (length leaves) 2)
      (catch 'fail
        (let (prev-left root-text field-names)
          (dotimes (i (length leaves))
            (let* ((leaf (nth i leaves))
                   (left (pedregal-sugar--nil-chain-leaf-left leaf)))
              (unless left (throw 'fail nil))
              (if (= i 0)
                  (progn
                    (unless (string= (treesit-node-type left) "identifier")
                      (throw 'fail nil))
                    (setq root-text (pedregal-sugar--node-text left))
                    (setq prev-left left))
                (let ((name (pedregal-sugar--nil-chain-getter-field left prev-left)))
                  (unless name (throw 'fail nil))
                  (push name field-names)
                  (setq prev-left left)))))
          (cons root-text (nreverse field-names)))))))

(defun pedregal-sugar--scan-nil-chain (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "if_statement")
          (let ((cond (treesit-node-child-by-field-name node "condition")))
            (when cond
              (let ((parsed (pedregal-sugar--nil-chain-parse cond)))
                (when parsed
                  (push (cons cond parsed) result))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun pedregal-sugar--nil-chain-make-display (root-text field-names)
  "Build the optional-chaining display string from ROOT-TEXT and FIELD-NAMES."
  (let ((muted (propertize "?." 'face 'pedregal-sugar-muted-face)))
    (concat (propertize root-text 'face 'default)
            (mapconcat (lambda (f) (concat muted (propertize f 'face 'default)))
                       field-names
                       ""))))

(defun pedregal-sugar--build-nil-chain-entry (raw)
  (let* ((cond-node   (car raw))
         (parsed      (cdr raw))
         (root-text   (car parsed))
         (field-names (cdr parsed))
         (cs          (treesit-node-start cond-node))
         (ce          (treesit-node-end cond-node))
         (disp        (pedregal-sugar--nil-chain-make-display root-text field-names))
         (ov          (make-overlay cs ce nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display disp)
    (overlay-put ov 'evaporate t)
    (vector cs ce cs ce disp ov)))

(defun pedregal-sugar--rehide-nil-chain (entry)
  (let ((ov (make-overlay (aref entry 2) (aref entry 3) nil t nil)))
    (overlay-put ov 'pedregal-sugar t)
    (overlay-put ov 'display (aref entry 4))
    (overlay-put ov 'evaporate t)
    (aset entry 5 ov)))

(pedregal-sugar-register-pattern
 (pedregal-sugar--make-pattern
  :name         'nil-chain
  :entries-var  'pedregal-sugar--nil-chain
  :revealed-var 'pedregal-sugar--nil-chain-revealed
  :scan-fn      #'pedregal-sugar--scan-nil-chain
  :build-fn     #'pedregal-sugar--build-nil-chain-entry
  :ov-indices   '(5)
  :rehide-fn    #'pedregal-sugar--rehide-nil-chain))

(pedregal-sugar--reset-faces)

;; On reload, forcibly nil all entry caches so stale vectors from a prior schema
;; don't survive into the new session. Overlays evaporate on their own.
(dolist (p pedregal-sugar--patterns)
  (set (pedregal-sugar-pattern-entries-var p) nil)
  (set (pedregal-sugar-pattern-revealed-var p) nil))

(provide 'pedregal-sugar-mode)
;;; pedregal-sugar-mode.el ends here
