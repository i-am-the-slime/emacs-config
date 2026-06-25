;;; go-sugar-mode.el --- Visual sugar for idiomatic Go patterns via tree-sitter -*- lexical-binding: t; -*-

(require 'treesit)
(require 'cl-lib)

(defgroup go-sugar nil
  "Visual sugar for Go code using tree-sitter."
  :group 'go)

(defface go-sugar-throw-face
  '((t :foreground "#858392" :slant italic))
  "Face for the `or throw' suffix in go-sugar collapsed forms.")

;;; ── Pattern registration ────────────────────────────────────────────────────
;;
;; To add a new pattern, define:
;;   1. A buffer-local var for entries:  (defvar-local go-sugar--mything nil)
;;   2. A buffer-local var for revealed: (defvar-local go-sugar--mything-revealed nil)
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
;; Then call (go-sugar-register-pattern ...) at the bottom of the file.

(cl-defstruct (go-sugar-pattern (:constructor go-sugar--make-pattern))
  name entries-var revealed-var scan-fn build-fn ov-indices rehide-fn
  (invalidate-fn nil))

(defvar go-sugar--patterns nil
  "List of registered `go-sugar-pattern' structs (most-recently-added first).")

(defun go-sugar-register-pattern (p)
  "Register pattern P, replacing any existing pattern with the same name."
  (setq go-sugar--patterns
        (cons p (cl-remove (go-sugar-pattern-name p) go-sugar--patterns
                           :key #'go-sugar-pattern-name))))

;;; ── Generic engine ──────────────────────────────────────────────────────────

(defun go-sugar--entry-hidden-p (entry ov-indices)
  "Return non-nil if any overlay slot in ENTRY at OV-INDICES is live."
  (cl-some (lambda (i) (aref entry i)) ov-indices))

(defun go-sugar--clear-entry-overlays (entry ov-indices)
  (dolist (i ov-indices)
    (let ((ov (aref entry i)))
      (when (and ov (overlay-buffer ov)) (delete-overlay ov)))
    (aset entry i nil)))

(defun go-sugar--clear-pattern (p)
  (let ((ev (go-sugar-pattern-entries-var p))
        (rv (go-sugar-pattern-revealed-var p))
        (oi (go-sugar-pattern-ov-indices p)))
    (dolist (e (symbol-value ev))
      (go-sugar--clear-entry-overlays e oi))
    (set ev nil)
    (set rv nil)))

(defun go-sugar--build-pattern-cache (p)
  "Clear and fully rebuild overlay cache for pattern P in current buffer."
  (go-sugar--clear-pattern p)
  (when (and (treesit-available-p) (treesit-language-available-p 'go))
    (let ((ev       (go-sugar-pattern-entries-var p))
          (scan-fn  (go-sugar-pattern-scan-fn p))
          (build-fn (go-sugar-pattern-build-fn p))
          (root     (treesit-buffer-root-node)))
      (set ev (delq nil (mapcar build-fn (funcall scan-fn root)))))))

(defun go-sugar--process-pattern (pos p)
  "Reveal/rehide for pattern P at buffer position POS.
Hot path — only integer comparisons and overlay slot reads."
  (let* ((ev       (go-sugar-pattern-entries-var p))
         (rv       (go-sugar-pattern-revealed-var p))
         (oi       (go-sugar-pattern-ov-indices p))
         (rehide   (go-sugar-pattern-rehide-fn p))
         (entries  (symbol-value ev))
         (revealed (symbol-value rv)))
    ;; Rehide entries whose zone point has left
    (when revealed
      (let (still)
        (dolist (range revealed)
          (if (and (>= pos (car range)) (< pos (cdr range)))
              (push range still)
            (let ((entry (cl-find-if (lambda (e)
                                       (and (= (aref e 0) (car range))
                                            (= (aref e 1) (cdr range))))
                                     entries)))
              (when entry (funcall rehide entry)))))
        (set rv still)))
    ;; Reveal entry under point if currently hidden
    (let ((entry (cl-find-if (lambda (e)
                               (and (>= pos (aref e 0)) (< pos (aref e 1))))
                             entries)))
      (when (and entry (go-sugar--entry-hidden-p entry oi))
        (go-sugar--clear-entry-overlays entry oi)
        (set rv (cons (cons (aref entry 0) (aref entry 1))
                      (symbol-value rv)))))))

;;; ── Buffer-local core state ─────────────────────────────────────────────────

(defvar-local go-sugar--last-point nil)
(defvar-local go-sugar--change-timer nil)

;;; ── Mode hooks ──────────────────────────────────────────────────────────────

(defun go-sugar--post-command ()
  "Reveal overlay under point; rehide overlays point has left. Hot path."
  (unless (eq (point) go-sugar--last-point)
    (setq go-sugar--last-point (point))
    (let ((pos (point)))
      (dolist (p go-sugar--patterns)
        (go-sugar--process-pattern pos p)))))

(defun go-sugar--clear-all ()
  (dolist (p go-sugar--patterns)
    (go-sugar--clear-pattern p)))

(defun go-sugar--build-all-caches ()
  (dolist (p go-sugar--patterns)
    (go-sugar--build-pattern-cache p)))

(defun go-sugar--on-change (beg end &rest _)
  (when go-sugar--change-timer
    (cancel-timer go-sugar--change-timer))
  (setq go-sugar--change-timer
        (run-with-idle-timer
         0.3 nil
         (lambda (buf b e)
           (when (buffer-live-p buf)
             (with-current-buffer buf
               (dolist (p go-sugar--patterns)
                 (let ((inv (go-sugar-pattern-invalidate-fn p)))
                   (if inv
                       (funcall inv b e)
                     (go-sugar--build-pattern-cache p)))))))
         (current-buffer) beg end)))

;;;###autoload
(define-minor-mode go-sugar-mode
  "Visual sugar for idiomatic Go patterns using invisible overlays."
  :lighter " GoSugar"
  (if go-sugar-mode
      (progn
        (unless (and (treesit-available-p) (treesit-language-available-p 'go))
          (user-error "go-sugar-mode requires tree-sitter with Go grammar"))
        (add-to-invisibility-spec '(go-sugar . nil))
        (add-hook 'after-change-functions #'go-sugar--on-change nil t)
        (add-hook 'post-command-hook #'go-sugar--post-command nil t)
        (run-with-idle-timer
         0.1 nil
         (lambda (buf)
           (when (buffer-live-p buf)
             (with-current-buffer buf
               (go-sugar--build-all-caches)
               (force-window-update buf))))
         (current-buffer)))
    (remove-from-invisibility-spec '(go-sugar . nil))
    (remove-hook 'after-change-functions #'go-sugar--on-change t)
    (remove-hook 'post-command-hook #'go-sugar--post-command t)
    (when go-sugar--change-timer
      (cancel-timer go-sugar--change-timer)
      (setq go-sugar--change-timer nil))
    (go-sugar--clear-all)))

;;; ── Helpers shared by patterns ──────────────────────────────────────────────

(defun go-sugar--node-text (node)
  (treesit-node-text node t))

(defun go-sugar--node-children (node)
  (let ((count (treesit-node-child-count node t)) children)
    (dotimes (i count)
      (push (treesit-node-child node i t) children))
    (nreverse children)))

(defun go-sugar--make-invis-ov (start end)
  (let ((ov (make-overlay start end nil t nil)))
    (overlay-put ov 'go-sugar t)
    (overlay-put ov 'invisible 'go-sugar)
    (overlay-put ov 'evaporate t)
    ov))

;;; ── Pattern: err-pairs ──────────────────────────────────────────────────────
;;
;; Collapses:  result, err := f()
;;             if err != nil { return ..., err }
;; Into:       result := f() or throw

(defvar-local go-sugar--pairs nil)
(defvar-local go-sugar--pairs-revealed nil)

(defun go-sugar--lhs-has-err-p (lhs)
  (cl-some (lambda (c)
              (and (string= (treesit-node-type c) "identifier")
                   (string= (go-sugar--node-text c) "err")))
            (go-sugar--node-children lhs)))

(defun go-sugar--if-checks-err-p (if-node)
  (let ((cond (treesit-node-child-by-field-name if-node "condition")))
    (and cond
         (string= (treesit-node-type cond) "binary_expression")
         (let ((l  (treesit-node-child-by-field-name cond "left"))
               (r  (treesit-node-child-by-field-name cond "right"))
               (op (treesit-node-child-by-field-name cond "operator")))
           (and l r op
                (string= (go-sugar--node-text l)  "err")
                (string= (go-sugar--node-text r)  "nil")
                (string= (go-sugar--node-text op) "!="))))))

(defun go-sugar--if-body-is-simple-return-p (if-node)
  (let ((body (treesit-node-child-by-field-name if-node "consequence")))
    (when body
      (let ((stmts (go-sugar--node-children body)))
        (and (= (length stmts) 1)
             (string= (treesit-node-type (car stmts)) "return_statement"))))))

(defun go-sugar--scan-pairs (root)
  (let (result stack)
    (push root stack)
    (while stack
      (let* ((node (pop stack))
             (kids (go-sugar--node-children node))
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
                             (go-sugar--lhs-has-err-p lhs)
                             (go-sugar--if-checks-err-p next)
                             (go-sugar--if-body-is-simple-return-p next))
                    (push (cons child next) result)))
              (push child stack))
            (setq i (1+ i))))))
    result))

(defun go-sugar--pair-replacement (decl)
  (let* ((lhs  (treesit-node-child-by-field-name decl "left"))
         (rhs  (treesit-node-child-by-field-name decl "right"))
         (vars (cl-remove-if (lambda (c)
                               (and (string= (treesit-node-type c) "identifier")
                                    (string= (go-sugar--node-text c) "err")))
                             (go-sugar--node-children lhs)))
         (lstr (when vars
                 (mapconcat (lambda (n)
                              (propertize (go-sugar--node-text n)
                                          'face 'font-lock-variable-name-face))
                            vars
                            (propertize ", " 'face 'default))))
         (rstr (buffer-substring-no-properties
                (treesit-node-start rhs) (treesit-node-end rhs)))
         (throw (propertize " or throw" 'face 'go-sugar-throw-face)))
    (if lstr (concat lstr (propertize " := " 'face 'default) rstr throw)
      (concat rstr throw))))

(defun go-sugar--build-pair-entry (raw)
  (let* ((decl (car raw))
         (if-s (cdr raw))
         (ds   (treesit-node-start decl))
         (de   (treesit-node-end decl))
         (ie   (treesit-node-end if-s))
         (repl (go-sugar--pair-replacement decl))
         (ov-a (make-overlay ds de nil t nil))
         (ov-b (make-overlay de ie nil t nil)))
    (overlay-put ov-a 'go-sugar t)
    (overlay-put ov-a 'display repl)
    (overlay-put ov-a 'evaporate t)
    (overlay-put ov-b 'go-sugar t)
    (overlay-put ov-b 'invisible 'go-sugar)
    (overlay-put ov-b 'evaporate t)
    ;; [zone-start zone-end ov-display ov-invis]
    ;;   0          1        2          3
    (vector ds ie ov-a ov-b)))

(defun go-sugar--rehide-pair (entry)
  ;; Cold path — tree-sitter is fine here.
  (when (and (treesit-available-p) (treesit-language-available-p 'go))
    (let* ((ds   (aref entry 0))
           (root (treesit-buffer-root-node))
           (dn   (treesit-node-descendant-for-range root ds ds t))
           (decl (treesit-parent-until
                  dn (lambda (n)
                       (string= (treesit-node-type n) "short_var_declaration"))))
           (if-s (when decl
                   (let* ((par  (treesit-node-parent decl))
                          (sibs (go-sugar--node-children par))
                          (idx  (cl-position decl sibs :test #'treesit-node-eq)))
                     (when idx (nth (1+ idx) sibs))))))
      (when (and decl if-s (go-sugar--if-checks-err-p if-s))
        (let ((new (go-sugar--build-pair-entry (cons decl if-s))))
          (aset entry 2 (aref new 2))
          (aset entry 3 (aref new 3)))))))

(defun go-sugar--invalidate-pairs (beg end)
  (when (and (treesit-available-p) (treesit-language-available-p 'go))
    (let (affected unaffected)
      (dolist (e go-sugar--pairs)
        (if (and (< (aref e 0) end) (> (aref e 1) beg))
            (push e affected)
          (push e unaffected)))
      (dolist (e affected)
        (go-sugar--clear-entry-overlays e '(2 3)))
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
                           (go-sugar--build-pair-entry raw))))
                     (go-sugar--scan-pairs (or scope root))))))
        (setq go-sugar--pairs (append unaffected new-entries))))))

(go-sugar-register-pattern
 (go-sugar--make-pattern
  :name          'pairs
  :entries-var   'go-sugar--pairs
  :revealed-var  'go-sugar--pairs-revealed
  :scan-fn       #'go-sugar--scan-pairs
  :build-fn      #'go-sugar--build-pair-entry
  :ov-indices    '(2 3)
  :rehide-fn     #'go-sugar--rehide-pair
  :invalidate-fn #'go-sugar--invalidate-pairs))

;;; ── Pattern: builders ───────────────────────────────────────────────────────
;;
;; Collapses:  pkg.Foo_builder{ ... }.Build()
;; Into:       Foo{ ... }

(defvar-local go-sugar--builders nil)
(defvar-local go-sugar--builders-revealed nil)

(defun go-sugar--scan-builders (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let* ((operand (treesit-node-child-by-field-name fn "operand"))
                     (field   (treesit-node-child-by-field-name fn "field"))
                     (fn-text (when field (go-sugar--node-text field))))
                (when (and (string= fn-text "Build")
                           operand
                           (string= (treesit-node-type operand) "composite_literal"))
                  (let* ((tn (treesit-node-child-by-field-name operand "type"))
                         (tt (when tn (go-sugar--node-text tn))))
                    (when (and tt (string-suffix-p "_builder" tt))
                      (push node result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun go-sugar--build-builder-entry (node)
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
                (go-sugar--make-invis-ov suffix-start suffix-end)
                (go-sugar--make-invis-ov operand-end call-end)
                (when pkg-start (go-sugar--make-invis-ov pkg-start pkg-end)))))))

(defun go-sugar--rehide-builder (entry)
  (aset entry 7 (go-sugar--make-invis-ov (aref entry 2) (aref entry 3)))
  (aset entry 8 (go-sugar--make-invis-ov (aref entry 4) (aref entry 1)))
  (aset entry 9 (when (aref entry 5)
                  (go-sugar--make-invis-ov (aref entry 5) (aref entry 6)))))

(go-sugar-register-pattern
 (go-sugar--make-pattern
  :name         'builders
  :entries-var  'go-sugar--builders
  :revealed-var 'go-sugar--builders-revealed
  :scan-fn      #'go-sugar--scan-builders
  :build-fn     #'go-sugar--build-builder-entry
  :ov-indices   '(7 8 9)
  :rehide-fn    #'go-sugar--rehide-builder))

;;; ── Pattern: wrappers ───────────────────────────────────────────────────────
;;
;; Collapses:  wrapperspb.String("x") → "x"
;;             ptr.To(v)              → v

(defvar-local go-sugar--wrappers nil)
(defvar-local go-sugar--wrappers-revealed nil)

(defconst go-sugar--wrapperspb-fns
  '("String" "Int32" "Int64" "UInt32" "UInt64" "Float" "Double" "Bool" "Bytes"))

(defun go-sugar--scan-wrappers (root)
  (let (result (stack (list root)))
    (while stack
      (let* ((node (pop stack))
             (type (treesit-node-type node)))
        (when (string= type "call_expression")
          (let ((fn (treesit-node-child-by-field-name node "function")))
            (when (and fn (string= (treesit-node-type fn) "selector_expression"))
              (let* ((operand (treesit-node-child-by-field-name fn "operand"))
                     (field   (treesit-node-child-by-field-name fn "field"))
                     (op-text (when operand (go-sugar--node-text operand)))
                     (fn-text (when field   (go-sugar--node-text field))))
                (when (and op-text fn-text
                           (or (and (string= op-text "wrapperspb")
                                    (member fn-text go-sugar--wrapperspb-fns))
                               (and (string= op-text "ptr")
                                    (string= fn-text "To"))))
                  (let* ((args     (treesit-node-child-by-field-name node "arguments"))
                         (arg-list (when args (go-sugar--node-children args))))
                    (when (= (length arg-list) 1)
                      (push (cons node (car arg-list)) result))))))))
        (let ((count (treesit-node-child-count node t)))
          (dotimes (i count)
            (push (treesit-node-child node i t) stack)))))
    result))

(defun go-sugar--build-wrapper-entry (raw)
  (let* ((call     (car raw))
         (arg      (cdr raw))
         (cs       (treesit-node-start call))
         (ce       (treesit-node-end call))
         (arg-text (buffer-substring (treesit-node-start arg) (treesit-node-end arg)))
         (ov (make-overlay cs ce nil t nil)))
    (overlay-put ov 'go-sugar t)
    (overlay-put ov 'display arg-text)
    (overlay-put ov 'evaporate t)
    ;; [zone-start zone-end arg-text ov]
    ;;   0          1        2        3
    (vector cs ce arg-text ov)))

(defun go-sugar--rehide-wrapper (entry)
  (let ((ov (make-overlay (aref entry 0) (aref entry 1) nil t nil)))
    (overlay-put ov 'go-sugar t)
    (overlay-put ov 'display (aref entry 2))
    (overlay-put ov 'evaporate t)
    (aset entry 3 ov)))

(go-sugar-register-pattern
 (go-sugar--make-pattern
  :name         'wrappers
  :entries-var  'go-sugar--wrappers
  :revealed-var 'go-sugar--wrappers-revealed
  :scan-fn      #'go-sugar--scan-wrappers
  :build-fn     #'go-sugar--build-wrapper-entry
  :ov-indices   '(3)
  :rehide-fn    #'go-sugar--rehide-wrapper))

(provide 'go-sugar-mode)
;;; go-sugar-mode.el ends here
