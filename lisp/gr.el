;;; -*- lexical-binding: t; no-byte-compile: t; -*-
;;; Graph-runner build, run, and test helpers for Doom.
;;; Debugging is handled by `dape' (see config.el).
;;; Bindings live under the local leader (SPC m), scoped to go-mode/go-ts-mode:
;;;   SPC m B  build (make gr)
;;;   SPC m R  build + run
;;;   SPC m G  unit tests (make test)

(require 'subr-x)
(declare-function map! nil)
(defvar dape-configs nil)
(defvar dape-command-cwd)
(declare-function dape nil)
(declare-function dape--config-eval nil)
;; gr-test-list.el lives next to this file.
(let ((dir (file-name-directory (or load-file-name
                                    (bound-and-true-p byte-compile-current-file)))))
  (when dir
    (add-to-list 'load-path dir))
  (load (concat dir "gr-test-list")))

;;; --- commands ---------------------------------------------------------

(defun my/gr-compile ()
  "Build graph-runner via `make gr'."
  (interactive)
  (compile (format "make -C %s gr" (expand-file-name "~/code/graph-runner"))))

(defun my/gr-run ()
  "Build and run graph-runner against the test graphs."
  (interactive)
  (let ((default-directory (expand-file-name "~/code/graph-runner")))
    (compile "make gr && ./cmd/gr/gr run test/e2e/graphs --pretty --traces_format=stdout --metrics_format=off")))

(defun my/gr-test ()
  "Run graph-runner unit tests via `make test'."
  (interactive)
  (compile (format "make -C %s test" (expand-file-name "~/code/graph-runner"))))

(defun my/gr-test-pkg ()
  "Run `go test` for the current package."
  (interactive)
  (compile (format "cd %s && go test -v ./"
                   (file-name-directory (buffer-file-name)))))

(defun my/gr-test-file ()
  "Run `go test` for the current file's package, verbose."
  (interactive)
  (compile (format "cd %s && go test -v ./"
                   (file-name-directory (buffer-file-name)))))

(defun my/gr-test-fn ()
  "Run the Go test function at point."
  (interactive)
  (let* ((fn (save-excursion
               (treesit-beginning-of-defun)
               (when (looking-at "func\\s-+Test")
                 (thing-at-point 'symbol))))
         (pkg-dir (file-name-directory (buffer-file-name))))
    (if fn
        (compile (format "cd %s && go test -v -run ^%s$ ./"
                         pkg-dir fn))
      (user-error "Not on a Test function"))))

;;; --- interactive launcher (gum-like selection via vertico) -------------

(defcustom my/gr-graphs-dir
  (expand-file-name "test/e2e/graphs" "~/code/graph-runner")
  "Directory containing graph source directories."
  :type 'directory
  :group 'graph-runner)

(defun my/gr--list-graphs ()
  "Return an alist of (graph-name . full-path) for dirs with .go files."
  (let (graphs)
    (dolist (entry (directory-files my/gr-graphs-dir t "^[^.]"))
      (let ((name (file-name-nondirectory entry)))
        (unless (member name '("bin" "AGENTS.md"))
          (when (directory-files entry nil "\\.go$")
            (push (cons name entry) graphs)))))
    (sort graphs (lambda (a b) (string< (car a) (car b))))))

(defun my/gr--detect-nodes (graph-dir)
  "Return list of node names declared in GRAPH-DIR's Go source.
Parses `gr:\"name=...' tags and the `root:' field in graph.yaml."
  (let ((nodes
         (mapcar
          (lambda (f)
            (with-temp-buffer
              (insert-file-contents f)
              (goto-char (point-min))
              (let (matches)
                (while (re-search-forward "gr:\"name=\\([^\"]+\\)\"" nil t)
                  (push (match-string 1) matches))
                matches)))
          (directory-files-recursively graph-dir "\\.go$")))
        ;; Also try root: from graph.yaml as a fallback
        (yaml-root
         (when-let* ((yaml-files (directory-files graph-dir t "\\.graph\\.yaml$")))
           (with-temp-buffer
             (insert-file-contents (car yaml-files))
             (goto-char (point-min))
             (when (re-search-forward "^root:[[:space:]]*\\(.+\\)$" nil t)
               (string-trim (match-string 1)))))))
    (delete-dups
     (delq nil
           (append (apply #'append nodes)
                   (when yaml-root (list yaml-root)))))))

(defun my/gr--detect-entrypoint (graph-dir)
  "Return (SERVICE . METHOD) from GRAPH-DIR's graph.yaml, or nil."
  (when-let* ((yaml-files (directory-files graph-dir t "\\.graph\\.yaml$")))
    (with-temp-buffer
      (insert-file-contents (car yaml-files))
      (goto-char (point-min))
      (let (service method)
        (when (re-search-forward "^\\s-*service:[[:space:]]*\\(.+\\)$" nil t)
          (setq service (string-trim (match-string 1))))
        (when (re-search-forward "^\\s-*method:[[:space:]]*\\(.+\\)$" nil t)
          (setq method (string-trim (match-string 1))))
        (when (and service method)
          (cons service method))))))

(defun my/gr--format-graph-entry (name path)
  "Format a graph for display in the completing-read prompt."
  (let* ((nodes (my/gr--detect-nodes path))
         (entry (my/gr--detect-entrypoint path))
         (entry-str (if entry (format "%s/%s" (car entry) (cdr entry)) "no entrypoint"))
         (node-str (if nodes
                       (format "nodes: %s" (mapconcat #'identity (butlast nodes 0) ", "))
                     "")))
    (format "%-30s %s  %s" name entry-str node-str)))

(defun my/gr--default-args ()
  "Return the default arg list for `gr run'."
  '("--traces_format=off"
    "--metrics_format=off"
    "--logs_format=off"
    "--cache-disabled"
    "--log-level-server-off"
    "-p" "50052"
    "--port-http" "8080"))

(defun my/gr-launch ()
  "Interactively pick a graph, node, and args — then debug or run.

Uses `completing-read' (with vertico this gives gum-style fuzzy
selection) to walk through:
  1. Pick a graph (shows entrypoint + node names in the prompt)
  2. Pick a node (auto-detected from Go source / graph.yaml)
  3. Edit args (pre-filled with sensible defaults)
  4. Choose: debug under dape, or run in a compile buffer

Non-interactive callers can pass GRAPH, NODE, ARGS, and ACTION as
keyword args via `my/gr-launch-1'."
  (interactive)
  (let* ((graphs (my/gr--list-graphs))
         (graph-alist
          (mapcar (lambda (g)
                    (cons (my/gr--format-graph-entry (car g) (cdr g)) g))
                  graphs))
         ;; 1. Pick graph
         (choice (completing-read
                  "Graph: "
                  (mapcar #'car graph-alist)
                  nil t))
         (graph (cdr (assoc choice graph-alist)))
         (graph-name (car graph))
         (graph-dir (cdr graph))
         ;; 2. Pick node
         (nodes (my/gr--detect-nodes graph-dir))
         (node (if (> (length nodes) 1)
                   (completing-read "Node: " nodes nil t)
                 (or (car nodes) graph-name)))
         ;; 3. Edit args
         (default-args-str (mapconcat #'identity
                                      (my/gr--default-args) " "))
         (args-str (read-string
                    (format "Args (graph=%s node=%s): " graph-name node)
                    default-args-str))
         (args (split-string-and-unquote args-str))
         ;; 4. Pick action
         (action (completing-read
                  "Action: "
                  '("debug (dape)"
                    "run (compile buffer)"
                    "run (comint, interactive)")
                  nil t)))
    (cond
     ((string-prefix-p "debug" action)
      (my/gr--debug-with-dape graph-dir node args))
     ((string-prefix-p "run (compile" action)
      (my/gr--run-compile graph-dir node args))
     (t
      (my/gr--run-comint graph-dir node args)))))

(defun my/gr--setup-windows ()
  "Kill stale comint buffers from previous runs."
  (when (get-buffer "*gr-run*") (kill-buffer "*gr-run*"))
  (when (get-buffer "*gr-call*") (kill-buffer "*gr-call*")))

(defun my/gr--build-gr-and-node (graph-dir node)
  "Build the gr binary and the node binary for GRAPH-DIR/NODE.
Returns the path to the built graph directory (for `gr run`)."
  (let* ((repo (expand-file-name "~/code/graph-runner"))
         (gr-bin (expand-file-name "cmd/gr/gr" repo))
         (node-main-dir (expand-file-name (format "main_%s" node) graph-dir))
         (default-directory repo))
    (unless (zerop (call-process "go" nil "*gr-build*" nil
                                  "build" "-o" gr-bin "./cmd/gr"))
      (pop-to-buffer (get-buffer-create "*gr-build*"))
      (user-error "gr build failed, see *gr-build* buffer"))
    ;; Generate nodes.yaml if it doesn't exist yet
    (let ((nodes-yaml (expand-file-name (format "%s.nodes.yaml" node) graph-dir)))
      (unless (file-exists-p nodes-yaml)
        (unless (zerop (call-process gr-bin nil "*gr-build*" nil
                                     "yaml" (format "%s/..." graph-dir)))
          (pop-to-buffer (get-buffer-create "*gr-build*"))
          (user-error "gr yaml generation failed, see *gr-build* buffer"))))
    (let* ((debug-dir (expand-file-name "~/gr-debug"))
           (graph-name (file-name-nondirectory graph-dir))
           (node-bin-dir (expand-file-name graph-name debug-dir))
           (runner-dir (expand-file-name "runner-0" node-bin-dir))
           (node-bin (expand-file-name node runner-dir)))
      (make-directory runner-dir t)
      (unless (zerop (call-process "go" nil "*gr-build*" nil
                                   "build" "-o" node-bin
                                   (concat "./" (file-relative-name node-main-dir repo))))
        (pop-to-buffer (get-buffer-create "*gr-build*"))
        (user-error "node build failed, see *gr-build* buffer"))
      (set-file-modes node-bin #o755)
      (let ((graph-yaml-src (car (directory-files graph-dir t "\\.graph\\.yaml$"))))
        (when graph-yaml-src
          (copy-file graph-yaml-src (expand-file-name "graph.yaml" node-bin-dir) t)))
      (let ((nodes-yaml-src (expand-file-name
                              (format "%s.nodes.yaml" node) graph-dir)))
        (when (file-exists-p nodes-yaml-src)
          (copy-file nodes-yaml-src (expand-file-name "nodes.yaml" runner-dir) t)))
      node-bin-dir)))

(defun my/gr--debug-with-dape (graph-dir node args)
  "Launch gr under dape — attach mode.

Builds the gr + node binaries, starts `gr run` in a comint buffer,
then attaches dape (via dlv DAP) to the running PID. This avoids
the subprocess fork crash that happens with `dlv debug'/`dlv exec'
on macOS (graph runner spawns worker child processes that break
under ptrace launch mode).

Breakpoints in orchestrator code (internal/graph, internal/node, etc.)
work. Node code (calculate.go etc.) runs in a child process and can't
be debugged this way — write a unit test for that."
  (let* ((repo (expand-file-name "~/code/graph-runner"))
         (gr-bin (expand-file-name "cmd/gr/gr" repo))
         (built-graph-dir (my/gr--build-gr-and-node graph-dir node))
         (full-args (append (list "run" built-graph-dir "--static") args)))
    ;; Ensure dape is loaded before we try to use it in the timer
    (require 'dape)
    ;; Kill stale buffers + set up display-buffer rule for bottom-right
    (my/gr--setup-windows)
    ;; Start gr run in a comint buffer
    (let ((default-directory repo))
      (apply #'make-comint "gr-run" gr-bin nil full-args))
    ;; Show *gr-run* in the bottom window (rule handles placement)
    (display-buffer (get-buffer "*gr-run*"))
    (message "gr: started in *gr-run*, waiting for server...")
    ;; Asynchronously poll for "serving gRPC" in *gr-run*, then attach dape.
    ;; Uses a self-rescheduling timer (1s intervals) to avoid blocking Emacs
    ;; (sit-for/accept-process-output both deadlock with dape's DAP comms).
    (let ((waited 0))
      (letrec
          ((tick
            (lambda ()
              (let ((port
                     (with-current-buffer (get-buffer "*gr-run*")
                       (save-excursion
                         (goto-char (point-min))
                         (when (search-forward "serving gRPC" nil t)
                           (when (re-search-forward
                                  "\"Port\":\\([0-9]+\\)" nil t)
                             (match-string 1)))))))
                (cond
                 ;; Found the port — attach dape now
                 (port
                  (let ((pid (string-trim
                              (shell-command-to-string
                               (format "lsof -ti :%s 2>/dev/null" port)))))
                    (if (string-empty-p pid)
                        (progn
                          (pop-to-buffer (get-buffer "*gr-run*"))
                          (user-error "gr process not found on port %s" port))
                      (message "gr: PID %s on port %s, attaching dape..." pid port)
                      (add-to-list 'dape-configs
                                  `(gr-attach
                                    modes (go-mode go-ts-mode)
                                    command "dlv"
                                    command-args ("dap" "--listen" "127.0.0.1::autoport")
                                    command-cwd dape-command-cwd
                                    command-insert-stderr t
                                    port :autoport
                                    :request "attach"
                                    :type "go"
                                    :mode "local"
                                    :cwd ,repo
                                    :processId ,(string-to-number pid)))
                      (condition-case err
                          (dape (dape--config-eval 'gr-attach nil))
                        (error
                         (message "gr: dape attach failed: %s — gr still running, use SPC m k to kill" err))))))
                 ;; Timed out
                 ((>= waited 30)
                  (pop-to-buffer (get-buffer "*gr-run*"))
                  (user-error "gr didn't start within 30s, check *gr-run* buffer"))
                 ;; Not ready — reschedule for 1s later
                 (t
                  (setq waited (1+ waited))
                  (run-with-timer 1 nil tick)))))))
        (run-with-timer 1 nil tick)))))

(defun my/gr--run-compile (graph-dir node args)
  "Run gr in a compile buffer. Builds binaries first, then uses `gr run`."
  (let* ((repo (expand-file-name "~/code/graph-runner"))
         (built-graph-dir (my/gr--build-gr-and-node graph-dir node))
         (full-args (append (list "run" built-graph-dir "--static") args))
         (arg-str (mapconcat #'identity full-args " ")))
    (let ((default-directory repo))
      (compile (format "./cmd/gr/gr %s" arg-str)))))

(defun my/gr--run-comint (graph-dir node args)
  "Run gr in a comint buffer. Builds binaries first, then uses `gr run`."
  (let* ((repo (expand-file-name "~/code/graph-runner"))
         (gr-bin (expand-file-name "cmd/gr/gr" repo))
         (built-graph-dir (my/gr--build-gr-and-node graph-dir node))
         (full-args (append (list "run" built-graph-dir "--static") args)))
    (let ((default-directory repo))
      (apply #'make-comint "gr-run" gr-bin nil full-args))
    (pop-to-buffer (get-buffer "*gr-run*"))))

;;; --- quick launch (graph picker) -----------------------------------

(defun my/gr--resolve-graph-dir (graph-name)
  "Return the full path for GRAPH-NAME."
  (expand-file-name graph-name my/gr-graphs-dir))

(defun my/gr--detect-from-buffer ()
  "Detect graph name and node from the current buffer's file path.
Returns (GRAPH-NAME . NODE-NAME) or nil if not in a graph directory."
  (when-let* ((file (buffer-file-name)))
    (let* ((graphs-dir (file-truename my/gr-graphs-dir))
           (file-dir (file-name-directory file))
           (file-dir-truename (file-truename file-dir)))
      (when (string-prefix-p (file-name-as-directory graphs-dir)
                             file-dir-truename)
        (let* ((rel (substring file-dir-truename
                               (length (file-name-as-directory graphs-dir))))
               (graph-name (car (split-string rel "/")))
               (graph-dir (expand-file-name graph-name my/gr-graphs-dir)))
          (when (file-directory-p graph-dir)
            (let ((nodes (my/gr--detect-nodes graph-dir)))
              (when nodes
                (cons graph-name (car nodes))))))))))

(defun my/gr--pick-graph (prompt)
  "Interactively pick a graph, returning (GRAPH-NAME . GRAPH-DIR).
Shows entrypoint + nodes in the prompt line."
  (let* ((graphs (my/gr--list-graphs))
         (choices (mapcar (lambda (g)
                            (cons (my/gr--format-graph-entry (car g) (cdr g)) g))
                          graphs))
         (choice (completing-read prompt (mapcar #'car choices) nil t))
         (graph (cdr (assoc choice choices))))
    graph))

(defun my/gr-quick-debug (&optional graph node)
  "Launch gr under dape — the \"play button\".

If the current buffer is inside a graph directory, debugs that graph.
Otherwise prompts for a graph from a clean list.
With prefix arg (C-u), always prompt."
  (interactive
   (let ((detected (unless current-prefix-arg (my/gr--detect-from-buffer))))
     (if detected
         (list (car detected) (cdr detected))
       (let* ((graph (my/gr--pick-graph "Debug graph: "))
              (graph-name (car graph))
              (graph-dir (cdr graph))
              (nodes (my/gr--detect-nodes graph-dir))
              (node (or (car nodes) graph-name)))
         (list graph-name node)))))
  (let* ((graph-dir (my/gr--resolve-graph-dir graph))
         (args (my/gr--default-args)))
    (message "gr: debug %s/%s" graph node)
    (my/gr--debug-with-dape graph-dir node args)))

(defun my/gr-quick-run (&optional graph node)
  "Run gr directly (no debugger) — the \"play button\" without debugger.
Auto-detects graph/node from current buffer, or prompts.
With prefix arg (C-u), always prompt."
  (interactive
   (let ((detected (unless current-prefix-arg (my/gr--detect-from-buffer))))
     (if detected
         (list (car detected) (cdr detected))
       (let* ((graph (my/gr--pick-graph "Run graph: "))
              (graph-name (car graph))
              (graph-dir (cdr graph))
              (nodes (my/gr--detect-nodes graph-dir))
              (node (or (car nodes) graph-name)))
         (list graph-name node)))))
  (let* ((graph-dir (my/gr--resolve-graph-dir graph))
         (args (my/gr--default-args)))
    (my/gr--run-comint graph-dir node args)))

;;; --- send requests --------------------------------------------------

;; Table of known sample requests for each graph.
;; Each entry: (graph-name proto-file service/method json-body)
(defconst my/gr-sample-requests
  '(("simple"      "simple.proto"      "example.Simple/Calculate"        "{\"a\":10,\"b\":32}")
    ("greet"       "greet.proto"       "example.Greet/Hi"               "{\"name\":\"mark\"}")
    ("demo"        "fanout.proto"      "example.Fanout/Foo"             "{\"fanout\":3}")
    ("fanout"      "fanout.proto"      "example.Fanout/Foo"             "{\"fanout\":3}")
    ("panicky"     "panicky.proto"     "example.Panicky/Panic"          "{\"message\":\"boom\"}")
    ("future"      "futures.proto"    "example.Futures/Greet"          "{\"name\":\"mark\"}")
    ("multigraph"  "multigraph.proto" "example.MultiGraph/Hi"          "{}")
    ("dv"          "dv.proto"          "example.DV/DVCall"              "{\"name\":\"mark\"}"))
  "Alist mapping graph name to sample request data.
Each entry is (GRAPH-NAME PROTO-FILE SERVICE/METHOD JSON-BODY).")

(defun my/gr--find-sample (graph-name)
  "Return (PROTO-FILE SERVICE/METHOD JSON-BODY) for GRAPH-NAME, or nil."
  (let ((entry (assoc graph-name my/gr-sample-requests)))
    (when entry
      (cdr entry))))

(defun my/gr--detect-running-graph ()
  "Detect which graph is currently running by inspecting the gr process.
Returns the graph name (string) or nil."
  (with-temp-buffer
    (call-process "ps" nil t nil "aux")
    (goto-char (point-min))
    ;; Match gr binary from graph-runner repo: `gr dev <path>' or `gr run <path>'
    (when (re-search-forward "cmd/gr/gr .*\\(dev\\|run\\) \\([^ ]+\\)" nil t)
      (let ((path (match-string 2)))
        (file-name-nondirectory (directory-file-name path))))))

(defun my/gr--detect-port ()
  "Return the port gr is listening on, parsed from the *gr-run* buffer.
Falls back to checking lsof, then 50052."
  (or (when (get-buffer "*gr-run*")
        (with-current-buffer (get-buffer "*gr-run*")
          (save-excursion
            (goto-char (point-min))
            (when (re-search-forward "\"Port\":\\([0-9]+\\)" nil t)
              (string-to-number (match-string 1))))))
      (when (zerop (shell-command "lsof -i :50052 >/dev/null 2>&1")) 50052)
      (when (zerop (shell-command "lsof -i :50051 >/dev/null 2>&1")) 50051)
      50052))

(defun my/gr-call ()
  "Send a test request to the running graph.

Auto-detects which graph is running and sends the appropriate sample
request. If the graph isn't in the sample table, falls back to
prompting for the graph name."
  (interactive)
  (let* ((proto-dir (expand-file-name "test/e2e/graphs/proto"
                                      (expand-file-name "~/code/graph-runner")))
         (port (my/gr--detect-port))
         (graph-name (or (my/gr--detect-running-graph)
                         (let ((d (my/gr--detect-from-buffer)))
                           (when d (car d)))))
         (sample (when graph-name (my/gr--find-sample graph-name))))
    (unless sample
      (let* ((graphs (mapcar #'car my/gr-sample-requests))
             (g (completing-read "Graph to call: " graphs nil t)))
        (setq sample (my/gr--find-sample g))))
    (let ((proto-file (nth 0 sample))
          (method (nth 1 sample))
          (json (nth 2 sample)))
      (let ((cmd (format "grpcurl -plaintext -import-path %s -proto %s -d '%s' 127.0.0.1:%s %s"
                          proto-dir proto-file json port method)))
        (message "gr: calling %s on port %d" method port)
        (make-comint "gr-call" shell-file-name nil shell-command-switch cmd)
        (pop-to-buffer (get-buffer "*gr-call*"))))))

(defun my/gr-kill-port ()
  "Kill stale gr/debug processes on ports 50051 and 50052.

Dape leaves behind __debug_bin* processes held by debugserver; these
need kill -9 and can survive a normal kill. This function force-kills
anything on either port plus orphaned debugserver processes targeting
graph-runner __debug_bin binaries."
  (interactive)
  (shell-command
   (mapconcat #'identity
     '("lsof -ti :50051 | xargs kill -9 2>/dev/null"
       "lsof -ti :50052 | xargs kill -9 2>/dev/null"
       "pkill -9 -f '__debug_bin.*graph-runner' 2>/dev/null"
       "pkill -9 -f 'debugserver.*__debug_bin' 2>/dev/null")
     "; "))
  (message "gr: cleared ports 50051 + 50052 (force)"))

;;; --- key bindings (original pattern) -------------------------------

;; Use the exact same pattern as the original gr.el: two
;; with-eval-after-load blocks, one per go mode map. This is the
;; pattern that worked before I touched it.

;; Cleanup on emacs quit so we don't orphan gr/dlv processes.
(add-hook 'kill-emacs-hook #'my/gr-kill-port)

(with-eval-after-load 'go-mode
  (map! :map go-mode-map :localleader
        (:prefix ("t" . "test")
          "t" #'+go/test-rerun
          "s" #'+go/test-single
          "f" #'+go/test-file
          "a" #'+go/test-all
          "n" #'+go/test-nested
          "l" #'my/gr-test-list)
        (:prefix ("b" . "build")
          "b" (cmd! (compile "go build"))
          "r" (cmd! (compile "go run .")))
        :desc "gr build"       "B" #'my/gr-compile
        :desc "gr run"         "R" #'my/gr-run
        :desc "gr launch"      "L" #'my/gr-launch
        :desc "gr debug"       "D" #'dape
        :desc "gr test all"    "G" #'my/gr-test
        :desc "gr quick debug" "d" #'my/gr-quick-debug
        :desc "gr quick run"   "r" #'my/gr-quick-run
        :desc "gr call"         "c" #'my/gr-call
        :desc "gr kill port"   "k" #'my/gr-kill-port))

(with-eval-after-load 'go-ts-mode
  (map! :map go-ts-mode-map :localleader
        (:prefix ("t" . "test")
          "t" #'+go/test-rerun
          "s" #'+go/test-single
          "f" #'+go/test-file
          "a" #'+go/test-all
          "n" #'+go/test-nested
          "l" #'my/gr-test-list)
        (:prefix ("b" . "build")
          "b" (cmd! (compile "go build"))
          "r" (cmd! (compile "go run .")))
        :desc "gr build"       "B" #'my/gr-compile
        :desc "gr run"         "R" #'my/gr-run
        :desc "gr launch"      "L" #'my/gr-launch
        :desc "gr debug"       "D" #'dape
        :desc "gr test all"    "G" #'my/gr-test
        :desc "gr quick debug" "d" #'my/gr-quick-debug
        :desc "gr quick run"   "r" #'my/gr-quick-run
        :desc "gr call"         "c" #'my/gr-call
        :desc "gr kill port"   "k" #'my/gr-kill-port))
