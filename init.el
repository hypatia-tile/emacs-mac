;;; init.el --- Emacs configuration -*- lexical-binding: t; -*-

;;; Package bootstrap

;; To display the backtrace when an error occurs, uncomment the following line. This is useful for debugging the configuration.
;; (setq debug-on-error t)

;; Use package manager
(require 'package)

;; Declare the source of package archives, "gnu", "nongnu", and "melpa".
(setq package-archives '(("melpa" . "https://melpa.org/packages/")
                         ("gnu"  . "https://elpa.gnu.org/packages/")
                         ("nongnu" . "https://elpa.nongnu.org/nongnu/")))

;; Isolate the write destination for saving customizations, never load it.
(setq custom-file (expand-file-name "emacs-custom-garbage.el" temporary-file-directory))

(package-initialize)

(unless package-archive-contents
  (package-refresh-contents))


;;; Environment: PATH & direnv

;; exec-path-from-shell: a GUI Emacs on macOS starts with a minimal PATH and
;; does not see tools installed via nix / homebrew / direnv. Import the login
;; shell's PATH (and friends) so `direnv', compilers, etc. are found. Run only
;; under a window system; in batch (health-check) this is skipped.
(use-package exec-path-from-shell
  :ensure t
  :config
  (when (memq window-system '(mac ns x))
    (exec-path-from-shell-initialize)))

;; envrc: apply each directory's .envrc (direnv) as a buffer-local environment,
;; so Emacs-native commands (compile, eglot, executable lookup) pick up the
;; per-directory nix flake dev shell. A new .envrc must be approved once with
;; `envrc-allow' (C-c e a). Needs `direnv' on PATH (exec-path-from-shell above).
;; vterm gets direnv for free via the zsh hook, so this covers the Emacs side.
(use-package envrc
  :ensure t
  :hook (after-init . envrc-global-mode)
  :bind-keymap ("C-c e" . envrc-command-map))


;;; Japanese input & notes

;; ddskk
;; To set the variable `skk-large-jisyo`, it is better to use `:custom`
;; block rather than `setq` in `:config` block.
;; See: (info "(use-package)User options")
;;
;; `skk-num-compute-henkan-key' is defined in skk-num.el and autoloaded, so
;; the call works. Several ddskk files call it without `declare-function',
;; and the native compiler warns that it is not known to be defined.
;; Upstream has not added the declaration. `elpa/' is replaced on upgrade,
;; so reapply it to the installed files when it is missing.
;; `declare-function' is compile-time only, so it does not load skk-num.
;; `skk-comp-do' let-binds `skk-num-list' because its comment says that not
;; having required skk-num can clobber a buffer-local value. A .elc from
;; before the declaration is older than the source; Emacs would keep loading
;; it and warn on every load, so that stale bytecode is removed.
(defun my-ddskk-declare-skk-num-compute-henkan-key ()
  "Declare `skk-num-compute-henkan-key' in installed ddskk files that call it."
  (when-let* ((lib (locate-library "skk-comp"))
              (dir (file-name-directory lib)))
    (dolist (file (directory-files dir t "\\.el\\'"))
      (when (file-writable-p file)
        (with-temp-buffer
          (insert-file-contents file)
          (let ((coding last-coding-system-used)
                (calls (save-excursion
                         (goto-char (point-min))
                         (re-search-forward
                          "(skk-num-compute-henkan-key[ \t\n]" nil t)))
                (defines (save-excursion
                           (goto-char (point-min))
                           (re-search-forward
                            "(defun skk-num-compute-henkan-key\\_>" nil t)))
                (declared (save-excursion
                            (goto-char (point-min))
                            (search-forward
                             "(declare-function skk-num-compute-henkan-key"
                             nil t))))
            (when (and calls (not defines))
              (unless declared
                (goto-char (point-min))
                (when (re-search-forward "^;;; Code:[ \t]*\n" nil t)
                  (insert "(declare-function skk-num-compute-henkan-key \"skk-num\" (key))\n")
                  (let ((coding-system-for-write (or coding 'iso-2022-jp)))
                    (write-region (point-min) (point-max) file nil 'silent))
                  (setq declared t)))
              (when declared
                (let ((elc (byte-compile-dest-file file)))
                  (when (and elc
                             (file-exists-p elc)
                             (file-newer-than-file-p file elc))
                    (delete-file elc)))))))))))

(use-package ddskk
  :ensure t
  :init
  (my-ddskk-declare-skk-num-compute-henkan-key)
  :custom
  (skk-large-jisyo "~/.local/share/skk/SKK-JISYO.L" "Path to the standard large dictionary file (SKK-JISYO.L).")
  :bind (("C-x C-j" . skk-mode)
         ("C-x j" . skk-auto-fill-mode)))

;; Org-mode
;; TODO: For now, I put in anything that sounds useful, since I need to
;; take some notes for my task management and the behavior seems good.
;; Although I should restructure this and add more comments for
;; reasoning, I use the current style for the time being.
(use-package org
  ;; Since Org-mode is a built-in package in Emacs, setting `:ensure t`
  ;; will cause Emacs to search for and try to install it from external
  ;; repositories. To prevent this, omit `:ensure t` or explicitly set
  ;; `:ensure nil` for built-in packages.
  :ensure nil
  :defer t
  :bind
  ("C-c l" . org-store-link)
  ("C-c a" . org-agenda)
  ("C-c c" . org-capture)
  :custom
  ;; A directory entry makes Org collect every matching .org file under it
  ;; (`org-agenda-file-regexp`), so TODOs in career/, projects/, knowledge/,
  ;; and the rest of org-notes all reach the agenda.
  (org-agenda-files '("~/org-notes") "Every .org file under org-notes.")
  ;; Refile stays on todo.org alone: its level-1 headings are the project
  ;; buckets. Expanding agenda must not widen the refile completion list.
  (org-refile-targets '(("~/org-notes/todo.org" :maxlevel . 1)))
  (org-refile-use-outline-path 'file)
  (org-outline-path-complete-in-steps nil)
  (org-default-notes-file "~/org-notes/inbox.org" "Target of the capture templates' (file \"\") and (file+headline \"\" ...).")
  ;; Keys follow `C-c c'. Defining any template replaces Org's built-in
  ;; fallback, so "t" is that fallback written out again, kept by hand.
  ;;   i  a bare note appended at the top level, stamped with date and time
  ;;   t  a TODO under the "Tasks" heading, stamped with the date and
  ;;      linked (%a) to wherever capture was invoked from
  ;;   j  a stream-of-thought entry (rants, ideas, ideals, leanings) in
  ;;      journal.org under a date tree, headed by the time. Unlike the
  ;;      inbox it is never refiled: it is a record to trace back through
  ;;      later. The tag prompt (%^g) completes from the file's #+TAGS
  ;;      line and can be skipped with RET.
  ;;   i and t, captured from inside a project, also get a PROJECT property
  ;;      naming it (`my-capture-project-drawer'), so the inbox shows which
  ;;      repository an item came from when it is refiled.
  ;;   p  a bare note, stamped like "i", appended to the current project's
  ;;      .local.org -- in a ghq clone a link into ~/org-notes/projects/
  ;;      (see `my-project-local-note-file'). The target is a
  ;;      function, so it is resolved on every capture and errors out
  ;;      outside a project instead of writing somewhere under $HOME.
  (org-capture-templates
   '(("i" "Inbox" entry (file "") "* %?\n%(my-capture-project-drawer)%U\n")
     ("t" "Task" entry (file+headline "" "Tasks") "* TODO %?\n%(my-capture-project-drawer)%u\n%a")
     ("j" "Journal" entry (file+olp+datetree "~/org-notes/journal.org")
      "* %<%H:%M> %^g\n%?")
     ("p" "Project note" entry (file my-project-local-note-file) "* %?\n%U\n"))
   "Capture raw notes (i) and tasks (t) into the inbox, thoughts (j) into the journal, project notes (p) into .local.org (a link into org-notes in a ghq clone).")
  (org-startup-indented t)
  (org-log-done 'time)
  (org-startup-folded t)
  (org-hide-emphasis-markers t)
  (org-startup-with-inline-images t)
  ;; The default `reorganize-frame' deletes every other window. Shackle
  ;; places the agenda when it can; `other-window' is what runs if it cannot.
  (org-agenda-window-setup 'other-window)
  ;; `<s' at the start of a line, then TAB, inserts a source block.
  ;; The same loader expands the other structure templates (`<q', `<e', ...).
  :config
  (require 'org-tempo)
  :hook
  (org-mode . visual-line-mode))

;; Zenn: export an Org file to Zenn Markdown with `C-c C-e z' (`z z' writes
;; <name>.md next to the .org file). Frontmatter comes from #+TITLE,
;; #+GFM_TAGS and #+GFM_CUSTOM_FRONT_MATTER. Loaded together with the export
;; dispatcher (ox), so it costs nothing until the first export.
(use-package ox-zenn
  :ensure t
  :after ox)


;;; Completion

;; Vertico: vertical interactive completion UI for the minibuffer.
;; It enhances the built-in `completing-read', so all commands that
;; read from the minibuffer (M-x, C-x C-f, C-x b, ...) get a vertical,
;; incrementally-filtered candidate list.
(use-package vertico
  :ensure t
  :init
  (vertico-mode))

;; Orderless: a completion style that matches space-separated components
;; in any order, anywhere in the candidate. Pairs with vertico, which only
;; handles how candidates are displayed, not how they are filtered.
(use-package orderless
  :ensure t
  :custom
  ;; Try `orderless' first, fall back to the built-in `basic' style so that
  ;; exact/prefix matching (and TAB completion) still works as expected.
  (completion-styles '(orderless basic))
  ;; For file paths, keep `partial-completion' so "/u/s/l" can expand to
  ;; "/usr/share/lib"; `orderless' is not ideal for path segments.
  (completion-category-overrides '((file (styles basic partial-completion)))))

;; Marginalia: add annotations (docstrings, file metadata, key bindings, ...)
;; in the right margin of minibuffer candidates. Display only -- it does not
;; affect how vertico lists or how orderless filters.
(use-package marginalia
  :ensure t
  :init
  (marginalia-mode))

;; Consult: a collection of practical search/navigation commands built on top
;; of the minibuffer completion (vertico). Many commands show a live preview.
;; These upgrade the standard keys in place (C-x b, M-y, C-s, M-g g); plain
;; isearch-forward moves to M-s s (see the Keybindings section).
(use-package consult
  :ensure t
  :bind (("C-x b" . consult-buffer)    ; replaces switch-to-buffer (+ recent, bookmarks)
         ("M-y"   . consult-yank-pop)   ; replaces yank-pop (preview the kill-ring)
         ("C-s"   . consult-line)       ; replaces isearch-forward (now on M-s s)
         ("M-g g" . consult-goto-line)  ; replaces goto-line (with preview)
         ("M-g i" . consult-imenu)      ; jump to a function/heading
         ("M-s g" . consult-grep)       ; grep across files
         ("M-s r" . consult-ripgrep)    ; ripgrep across the project
         ;; Upgrade the standard bookmark jump (C-x r b): consult-bookmark adds
         ;; a preview and can create a bookmark on the fly. C-x r m (set) and
         ;; C-x r l (list) stay as the built-in bookmark commands.
         ("C-x r b" . consult-bookmark)))

;; Corfu: in-buffer completion popup at point -- the buffer-local counterpart
;; to vertico (which handles the minibuffer). It displays whatever
;; `completion-at-point' offers, including eglot's LSP candidates.
(use-package corfu
  :ensure t
  :init
  (global-corfu-mode)
  :custom
  (corfu-auto t)               ; pop up automatically while typing
  ;; Let TAB do indentation first and completion when already indented, so
  ;; TAB is a natural trigger for the corfu popup.
  (tab-always-indent 'complete))

;; Cape: extra completion-at-point sources for corfu. Add buffer-word
;; completion (cape-dabbrev) and file-path completion (cape-file) to the global
;; capf list, so corfu offers them in ordinary buffers. Note: in eglot (LSP)
;; buffers eglot sets its own buffer-local capf, so LSP completion stays primary
;; there; merging buffer words into LSP buffers (cape-capf-super) is deferred.
(use-package cape
  :ensure t
  :init
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-file))

;; Copilot: ghost text from `copilot-language-server`, the same program
;; Neovim starts with `vim.lsp.enable "copilot"`. copilot.el speaks that
;; server's JSON-RPC itself, not through eglot -- most of the protocol is
;; not standard LSP, and one server is shared by every buffer. The binary
;; is the one already on PATH; `copilot-install-server` would download a
;; second copy and is not used. Sign-in is the server's own, the same
;; `github-copilot` config directory Neovim already uses (`M-x copilot-login`
;; only if a buffer reports NotAuthorized).
;;
;; Suggestions stay off until asked for. Neovim leaves inline completion
;; disabled and binds insert-mode `C-e` to `vim.lsp.inline_completion.get`,
;; which accepts the suggestion showing at point or requests one. `C-e` here
;; is `move-end-of-line`, so that command is `C-c i`. `C-c M-i` is Neovim's
;; `<leader>tc`: idle suggestions on or off. While a suggestion is showing,
;; the overlay map's `M-n` / `M-p` cycle it and `C-<tab>` takes the next
;; word. `TAB` is removed from that map so corfu's indent-then-complete
;; keeps the key. `SPC` is not a Copilot binding.
;;
;; The mode turns on only where Neovim would attach the server: a prog-mode
;; or text-mode file inside a Git work tree, whose name does not match
;; env, conf, local, or private.
(defconst my-copilot-skipped-file-name-regexp "env\\|conf\\|local\\|private"
  "File names Neovim's Copilot language server refuses to attach to.")

(defun my-copilot-skip-reason ()
  "Return why Copilot stays off in this buffer, or nil when it may run."
  (let ((file (buffer-file-name)))
    (cond
     ((or (null file) (not (derived-mode-p 'prog-mode 'text-mode)))
      "Copilot runs in prog and text files inside a Git work tree")
     ((string-match-p my-copilot-skipped-file-name-regexp
                      (file-name-nondirectory file))
      "Copilot stays off for this file name")
     ((null (locate-dominating-file file ".git"))
      "Copilot stays off outside a Git work tree")
     (t nil))))

(defun my-copilot-turn-on ()
  "Enable `copilot-mode' where Neovim would attach its Copilot server."
  (unless (or copilot-mode (my-copilot-skip-reason))
    (copilot-mode 1)))

(defun my-copilot-get ()
  "Accept the Copilot suggestion at point, or request one.
This is Neovim's insert-mode `C-e' (`vim.lsp.inline_completion.get')."
  (interactive)
  (when-let* ((reason (my-copilot-skip-reason)))
    (user-error "%s" reason))
  (unless copilot-mode
    (copilot-mode 1))
  (unless (copilot-accept-completion)
    (copilot-complete)))

(defun my-copilot-toggle-auto ()
  "Toggle idle Copilot suggestions, like Neovim's `<leader>tc'.
Off (the default) means a suggestion appears only after `my-copilot-get'."
  (interactive)
  (setq copilot-idle-delay (if copilot-idle-delay nil 0))
  (message "Copilot idle suggestions %s"
           (if copilot-idle-delay "on" "off")))

(use-package copilot
  :ensure t
  :demand t
  :hook (after-change-major-mode . my-copilot-turn-on)
  :bind (("C-c i" . my-copilot-get)
         ("C-c M-i" . my-copilot-toggle-auto))
  :custom
  ;; Ask only. Idle completion would also race corfu's popup.
  (copilot-idle-delay nil)
  ;; The default list starts with `evil-insert-state-p`. Evil is not in
  ;; this config; once idle suggestions are on, the predicate should be
  ;; the buffer-changed check alone.
  (copilot-enable-predicates '(copilot--buffer-changed))
  :config
  ;; Active only while a suggestion is visible. The package binds both
  ;; event names to accept. Left in place, Tab accepts the suggestion
  ;; instead of indenting or popping corfu.
  (keymap-unset copilot-completion-map "TAB")
  (keymap-unset copilot-completion-map "<tab>"))

;; Which-key: after starting a key sequence, pop up the available follow-up
;; keys (e.g. press C-x and pause to see every C-x binding). Built into
;; Emacs 30, so no installation is needed (:ensure nil, like org).
(use-package which-key
  :ensure nil
  :init
  (which-key-mode))


;;; Tools

;; Project switching: ghq owns the clone layout under `ghq root', and asking
;; it on each prompt keeps that listing the source of truth -- a repo cloned a
;; minute ago shows up with no bookkeeping. project.el's own record of visited
;; projects is switched off (see below), so the repos ghq does not manage are
;; named here instead.
(defconst my-project-extra-roots
  '("~/.emacs.d/" "~/org-notes/")
  "Projects offered at `C-x p p' that ghq does not manage.")

(defun my-ghq-prompt-project-dir ()
  "Prompt for a ghq clone, or one of `my-project-extra-roots'."
  (let* ((root (file-name-as-directory (car (process-lines "ghq" "root"))))
         (clones (mapcar (lambda (repo)
                           (file-name-as-directory (expand-file-name repo root)))
                         (process-lines "ghq" "list"))))
    (completing-read "Project: " (append clones my-project-extra-roots) nil t)))

;; Project-local notes: each project keeps its own Org notes in .local.org at
;; its root (attachments and split files, if any, under .local-note/). Both
;; paths are ignored by the global git ignore that dotfiles-mac manages, so
;; they never enter a clone. `C-x p n' visits the file and `C-c c p' captures
;; into it; outside a project both stop with an error.
;;
;; In a ghq clone .local.org is a symlink into org-notes, so the notes are
;; versioned and backed up there while still opening from the clone:
;;   ~/ghqrepo/github.com/hypatia-tile/foo/.local.org
;;     -> ~/org-notes/projects/github.com/hypatia-tile/foo.org
;; A clone with no .local.org yet gets the link on first use. Projects
;; outside the ghq root (`my-project-extra-roots') keep a plain file.
(defconst my-project-notes-directory "~/org-notes/projects/"
  "Where the notes behind each ghq clone's .local.org link live.")

(defun my-project-local-note-file ()
  "Return the current project's .local.org, or signal outside a project.
Under `ghq root' a missing .local.org is created as a symlink to the
project's note in `my-project-notes-directory'.  Only the link and its
target's directory are made; the note itself is written on the first
save or capture."
  (let* ((project (or (project-current)
                      (user-error "Not in a project: no .local.org to use")))
         (root (expand-file-name (project-root project)))
         (link (expand-file-name ".local.org" root))
         (ghq-root (file-name-as-directory
                    (expand-file-name (car (process-lines "ghq" "root"))))))
    ;; `file-symlink-p' as well: a link whose note is not written yet is
    ;; dangling, and `file-exists-p' alone would report it as missing.
    (when (and (not (file-symlink-p link))
               (not (file-exists-p link))
               (file-in-directory-p root ghq-root))
      (let ((note (concat (expand-file-name
                           (directory-file-name (file-relative-name root ghq-root))
                           my-project-notes-directory)
                          ".org")))
        (make-directory (file-name-directory note) t)
        (make-symbolic-link note link)))
    link))

(defun my-capture-project-drawer ()
  "Return a PROJECT property drawer for the buffer capture started from, or \"\"."
  (with-current-buffer (org-capture-get :original-buffer)
    (if-let* ((project (project-current)))
        (concat ":PROPERTIES:\n:PROJECT: " (project-name project) "\n:END:\n")
      "")))

(defun my-project-open-local-note ()
  "Visit the current project's .local.org; a new file is written on save."
  (interactive)
  (find-file (my-project-local-note-file)))

(use-package project
  :ensure nil
  :bind (:map project-prefix-map ("n" . my-project-open-local-note))
  :custom (project-prompter #'my-ghq-prompt-project-dir)
  :config
  ;; project.el otherwise appends every project visited to `project-list-file'.
  ;; The candidates above are the whole source of truth, so keep that
  ;; bookkeeping -- and the file it writes -- out of the picture.
  (advice-add 'project-remember-project :override #'ignore))

;; Magit: a full-featured git interface. `C-x g' opens the status buffer,
;; from which staging, committing, pushing, branching, log browsing, etc. are
;; all a few keys away. Press `?' inside any magit buffer for a menu.
(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

;; Vterm: a fast terminal emulator backed by libvterm, for day-to-day shell
;; work inside Emacs. `C-c t' opens one. It runs $SHELL (zsh), whose direnv
;; hook loads each directory's .envrc automatically. The native module is
;; compiled on first use (needs cmake + libtool, both installed).
(use-package vterm
  :ensure t
  :bind ("C-c t" . vterm))

;; agent-shell: a comint buffer that talks to coding agents over ACP, the
;; Agent Client Protocol. `C-c g' (`M-x agent-shell') picks an agent and
;; reuses a live shell; `C-u C-c g' starts another session, and
;; `C-u C-u C-c g' switches to an existing one. The package pulls in `acp'
;; and `shell-maker'. It does not install the agent programs themselves:
;; Claude is `claude-agent-acp', Codex is `codex-acp', Cursor is
;; `agent acp'. The `claude', `codex', and `cursor' binaries already on
;; PATH are different programs, and a missing one stops at shell creation
;; with the executable name and an install link.
(use-package agent-shell
  :ensure t
  :bind ("C-c g" . agent-shell))


;;; Window placement

;; Shackle decides where a command's buffer appears. A file or buffer asked
;; for by name is untouched: `C-x C-f', `C-x b', a bookmark, a project file
;; and `M-.' still use the selected window.
;;
;; `:align' splits the frame's root window, so the new window runs the full
;; height or the full width of the frame. The side is right when the selected
;; window is at least `split-width-threshold' columns wide (150 here), and
;; below when it is narrower. Shackle reuses a window that already shows the
;; same buffer, and `:select' moves point there.
;;
;; Help is the exception: a full-width band along the bottom, one third the
;; height of the frame. A link in a help page still replaces that page.
;; Emacs erases the one `*Help*' buffer before asking Shackle where to put
;; it, and Shackle then reuses the window that is already showing it.
;;
;; Magit status, diff, revision, stash and process are listed on purpose.
;; A Magit buffer opened from inside Magit, other than those, still replaces
;; the Magit window it came from.

(defun my-shackle-align ()
  "Return `right' or `below' for a Shackle rule.
Right when the selected window is at least `split-width-threshold'
columns wide, below otherwise."
  (if (>= (window-width) split-width-threshold)
      'right
    'below))

(use-package shackle
  :ensure t
  :custom
  (shackle-rules
   '((help-mode :align below :size 0.33 :select t)
     ((magit-status-mode magit-diff-mode magit-revision-mode
                         magit-stash-mode magit-process-mode)
      :align my-shackle-align :select t)
     ("\\`\\*vterm" :regexp t :align my-shackle-align :select t)
     ("\\`CAPTURE-" :regexp t :align my-shackle-align :select t)
     ("\\`\\*Org Agenda\\*" :regexp t :align my-shackle-align :select t)
     ((grep-mode "\\`\\*grep") :regexp t :align my-shackle-align :select t)))
  :config
  (shackle-mode 1))


;;; Languages & LSP

;; Eglot (built-in): a minimal LSP client. Auto-start the server for C/C++
;; (clangd), Rust (rust-analyzer), Go (gopls; eglot's built-in server table
;; already maps go-ts-mode, go-mod-ts-mode and go-work-ts-mode to it, so no
;; `eglot-server-programs' entry is needed), OCaml (ocamllsp; that same table
;; maps tuareg-mode, and so tuareg-interface-mode, to it), TypeScript/TSX
;; (typescript-language-server; that same table maps both ts modes to it),
;; LaTeX (texlab; AUCTeX's LaTeX-mode is recognized as a tex-mode derivative by
;; that same table), Python (python-ts-mode; that same table lists several
;; servers and starts the first one on PATH -- see the Python block below),
;; and Flix (`flix lsp'; entry below). Servers are found via PATH (exec-path-from-shell) or,
;; inside a project, via the flake toolchain that envrc applies; clangd reads
;; compile_commands.json. Standard Emacs facilities do the rest: eldoc (hover),
;; flymake (diagnostics, see below), xref (M-. ; go-back on C-c ,),
;; completion-at-point (shown by corfu). Rename: M-x eglot-rename. Format the
;; buffer with C-c f, which drives the server's formatter (e.g. rust-analyzer
;; -> rustfmt, gopls -> gofmt, ocamllsp -> ocamlformat) unless apheleia is
;; running in the buffer -- see `my-format-buffer' below; M-x eglot-format
;; handles a region. The key lives in eglot-mode-map, so it is active only in
;; LSP-managed buffers.
(use-package eglot
  :ensure nil
  :hook ((c-mode c++-mode rust-ts-mode
          go-ts-mode go-mod-ts-mode go-work-ts-mode
          tuareg-mode
          typescript-ts-mode tsx-ts-mode LaTeX-mode
          python-ts-mode flix-mode)
         . eglot-ensure)
  :bind (:map eglot-mode-map
              ("C-c f" . my-format-buffer))
  :config
  ;; eglot's built-in tex entry offers a choice between digestif and texlab and
  ;; picks digestif -- which has no formatting -- when both are present (the TeX
  ;; Live flake ships both). Pin tex modes (incl. AUCTeX's LaTeX-mode, a
  ;; tex-mode derivative) to texlab so completion, diagnostics and C-c f all
  ;; come from one server. texlab formats out of the box via latexindent, so no
  ;; extra workspace configuration is needed.
  (add-to-list 'eglot-server-programs '((tex-mode) . ("texlab")))
  ;; Flix: eglot has no built-in entry. The compiler is its own server.
  (add-to-list 'eglot-server-programs '((flix-mode) . ("flix" "lsp"))))

;; Rust: use the built-in tree-sitter mode. It needs the Rust grammar, so
;; record its source and install it once if missing -- but only under a window
;; system, to keep the batch health-check offline and fast. `.rs' maps to
;; rust-ts-mode; eglot (rust-analyzer) is started via the shared hook above.
(use-package rust-ts-mode
  :ensure nil
  :mode "\\.rs\\'"
  :init
  (require 'treesit)
  (add-to-list 'treesit-language-source-alist
               '(rust "https://github.com/tree-sitter/tree-sitter-rust"))
  (when (and (memq window-system '(mac ns x))
             (not (treesit-language-available-p 'rust)))
    (treesit-install-language-grammar 'rust)))

;; Go: use the built-in tree-sitter modes. All three live in go-ts-mode.el,
;; and loading it registers the associations itself: `.go' -> `go-ts-mode',
;; `go.mod' -> `go-mod-ts-mode', `go.work' -> `go-work-ts-mode', each through
;; a `*-maybe' command that stays in `fundamental-mode' until its grammar is
;; installed. The grammar sources (`go', `gomod', `gowork') are registered
;; there too, pinned to a commit, so this block only installs one when it is
;; missing -- and only under a window system, to keep the batch health-check
;; offline. eglot's built-in table already maps all three modes to gopls.
;; The server, and the `go' binary the mode's test keys call, come from the
;; project's flake via envrc. C-c f formats through gopls (gofmt). Organize
;; imports with M-x eglot-code-action-organize-imports. gopls keeps its
;; defaults. The mode's own keys stay: C-c C-t t / f / p run tests, C-c C-d
;; shows a docstring.
(use-package go-ts-mode
  :ensure nil
  :config
  (dolist (lang '(go gomod gowork))
    (when (and (memq window-system '(mac ns x))
               (not (treesit-language-available-p lang)))
      (treesit-install-language-grammar lang))))

;; OCaml: tuareg, the mode maintained with the language. Its autoloads
;; register `.ml' / `.mlp' / `.eliom' -> tuareg-mode, `.mli' / `.eliomi'
;; -> tuareg-interface-mode (a tuareg-mode derivative, so the eglot hook
;; above covers both), `.mly' -> tuareg-menhir-mode, and opam files ->
;; tuareg-opam-mode. eglot's built-in table already maps tuareg-mode to
;; ocamllsp. The server, and the `ocaml' binary the toplevel (C-c C-s)
;; calls, come from the project's flake via envrc. C-c f formats through
;; ocamllsp, which uses ocamlformat when the project has it. The mode's
;; own keys stay: C-c C-a switches between the implementation and the
;; interface. `.mll' has no mode here.
;;
;; tuareg-opam-mode writes through flymake aliases while the mode turns
;; on, even though linting stays off (`tuareg-opam-flymake' is nil). It
;; binds those aliases to names that, on Emacs 31, exist only once
;; `flymake-proc' is loaded, so an opam file otherwise errors with a
;; void variable. Retarget them after the library loads and before the
;; mode body runs.
(use-package tuareg
  :ensure t
  :defer t
  :init
  (with-eval-after-load 'tuareg-opam
    (require 'flymake-proc)
    (defvaralias 'tuareg-opam--flymake-proc-allowed-file-name-masks
      'flymake-proc-allowed-file-name-masks)
    (defvaralias 'tuareg-opam--flymake-proc-err-line-patterns
      'flymake-proc-err-line-patterns)))

;; dune files (`dune', `dune-project', `dune-workspace', `dune.inc'): the
;; major mode shipped with the dune build system. Syntax and indentation
;; only. ocamllsp is not started in these buffers.
(use-package dune
  :ensure t
  :defer t)

;; Lean 4: lean4-mode, maintained with the language community. It is not
;; in the package archives, so `:vc' clones it. `:rev :last-release'
;; checks out the commit that last changed the library's Version header,
;; which is 1.1.2. `.lean' opens in `lean4-mode'. The mode registers an
;; lsp-mode client: `lake serve' when lake is at least 3.1.0, otherwise
;; `lean --server'. The executable is searched for on `exec-path', and
;; the project is the outermost directory that contains `lean-toolchain'.
;; Both binaries come from the project's flake via envrc.
;;
;; The mode's default hook calls `lsp' at once. envrc applies the dev
;; shell from `after-change-major-mode-hook', which runs after the
;; major-mode hook, so `lake' would be looked up before the dev shell is
;; on `exec-path'. `lsp-deferred' starts the server from an idle timer,
;; after that hook, and only once the buffer is visible. The mode's own keys
;; stay: C-c C-i toggles the goals buffer, C-c C-p C-l builds with lake,
;; TAB indents, and S-SPC completes. The Lean input method is turned on
;; in these buffers.
(use-package lean4-mode
  :commands lean4-mode
  :vc (:url "https://github.com/leanprover-community/lean4-mode.git"
       :rev :last-release)
  :init
  (setq lean4-mode-hook '(lsp-deferred)))

;; TypeScript: use the built-in tree-sitter modes. `typescript-ts-mode' and
;; `tsx-ts-mode' both live in typescript-ts-mode.el, but they are siblings (both
;; derive from `typescript-ts-base-mode'), so each needs its own `:mode' entry
;; and its own eglot hook above. Unlike Rust, the two grammars share one
;; repository and sit in subdirectories, hence the longer source recipe
;; (LANG . (URL REVISION SOURCE-DIR)); REVISION nil means the default branch.
;; The install is guarded exactly like Rust's: only under a window system, so
;; the batch health-check stays offline and fast.
;;
;; typescript-language-server does not ship tsserver itself -- it resolves
;; `typescript/lib/tsserver.js' from the project's node_modules. So eglot fails
;; with "Could not find a valid TypeScript installation." until `npm install'
;; has run; that is the intended coupling (the LSP then matches the project's
;; own TypeScript version). Note also that C-c f runs tsserver's built-in
;; formatter here -- not Prettier, and it ignores .prettierrc. ESLint
;; diagnostics are out of this server's scope. Both are deferred until they
;; actually bite. Indentation needs no setting: `typescript-ts-mode-indent-offset'
;; already defaults to 2, matching the Next.js / Prettier convention.
(use-package typescript-ts-mode
  :ensure nil
  :mode (("\\.ts\\'"  . typescript-ts-mode)
         ("\\.tsx\\'" . tsx-ts-mode))
  :init
  (require 'treesit)
  (dolist (src '((typescript
                  "https://github.com/tree-sitter/tree-sitter-typescript"
                  nil "typescript/src")
                 (tsx
                  "https://github.com/tree-sitter/tree-sitter-typescript"
                  nil "tsx/src")))
    (add-to-list 'treesit-language-source-alist src)
    (when (and (memq window-system '(mac ns x))
               (not (treesit-language-available-p (car src))))
      (treesit-install-language-grammar (car src)))))

;; Flix: no package. flix/emacs (the official mode) is a bare prog-mode
;; derivative plus a jar downloader keyed on flix.toml that would bypass the
;; project's flake, so define the mode here. Everything else -- highlighting,
;; completion, diagnostics, C-c f -- comes from the compiler's own LSP server
;; (`flix lsp', over stdio; eglot entry above), which the project's flake puts
;; on PATH via envrc. Colour arrives as LSP semantic tokens, which Emacs 31's
;; eglot applies by itself; without a running server the buffer is plain text.
(define-derived-mode flix-mode prog-mode "Flix"
  "Major mode for the Flix programming language.")
(add-to-list 'auto-mode-alist '("\\.flix\\'" . flix-mode))

;; Python: use the built-in tree-sitter mode. Emacs 31 still opens .py files
;; in the regex-based `python-mode', so remap it to `python-ts-mode'. python.el
;; registers the grammar source itself (as go-ts-mode does), so this block only
;; installs the grammar when it is missing -- and only under a window system,
;; to keep the batch health-check offline.
;;
;; The language server comes from the project's flake via envrc; nothing
;; global is installed. eglot's built-in table maps python-ts-mode to a list
;; of servers (rass, pylsp, basedpyright, pyright, pyrefly, ty, jedi, ruff) and
;; starts the first one found on PATH; if several are found it asks. The
;; intended one is basedpyright: completion, hover docs, go-to-definition and
;; type errors -- the most help while learning the language. No server pin
;; here, so a project may provide another.
;;
;; No formatter yet: basedpyright does not format, so C-c f does nothing in a
;; Python buffer. When formatting is wanted, the likely step is apheleia with
;; Ruff for python-ts-mode only, the way Biome is wired for TypeScript.
(use-package python
  :ensure nil
  :init
  (add-to-list 'major-mode-remap-alist '(python-mode . python-ts-mode))
  :config
  (when (and (memq window-system '(mac ns x))
             (not (treesit-language-available-p 'python)))
    (treesit-install-language-grammar 'python)))

;; Markdown: highlighting only. Emacs 31 ships `markdown-ts-mode` and does
;; not enable it, because the mode is still experimental. It fontifies
;; headings, emphasis, code, links and lists from the `markdown` and
;; `markdown-inline` grammars, whose sources (pinned commits) the library
;; registers itself. Install those once, and only under a window system, so
;; the batch health-check stays offline and the first visit does not stop
;; at `treesit-auto-install-grammar' (`ask').
;;
;; The mode also edits tables, runs commands inside fenced code, and
;; fontifies each fence with that language's major mode. None of that is
;; wanted here, so those three switches stay off: a fence keeps one code
;; face. `TAB` in the mode map cycles outline visibility; it is removed so
;; `TAB` stays indent-then-complete, as everywhere else. The mode's other
;; keys (list continuation on `RET`, heading motion) are left in place.
;; Long lines wrap, as in Org.
(use-package markdown-ts-mode
  :ensure nil
  :demand t
  :mode (("\\.md\\'" . markdown-ts-mode)
         ("\\.markdown\\'" . markdown-ts-mode))
  :hook (markdown-ts-mode . visual-line-mode)
  :custom
  (markdown-ts-fontify-code-blocks-natively nil)
  (markdown-ts-enable-code-block-context-mode nil)
  (markdown-ts-enable-table-mode nil)
  :config
  (keymap-unset markdown-ts-mode-map "TAB")
  (keymap-unset markdown-ts-mode-map "<tab>")
  (dolist (lang '(markdown markdown-inline))
    (when (and (memq window-system '(mac ns x))
               (not (treesit-language-available-p lang)))
      (treesit-install-language-grammar lang))))

;; Apheleia: run a code formatter on save, asynchronously. The Next.js projects
;; use Biome (@biomejs/biome in devDependencies, biome.json at the root) as
;; their formatter and linter, so the formatter here has to be Biome and not
;; tsserver's built-in one -- tsserver formats by its own defaults and never
;; reads biome.json, so the two disagree on every save.
;;
;; Apheleia's `biome' recipe runs
;;   biome check --write --linter-enabled=false --stdin-file-path FILE
;; so it formats and applies the `assist' actions (organizeImports) while
;; leaving lint alone. It invokes Biome through the bundled `apheleia-npx'
;; script, which walks up to package.json and prefers the project's own
;; node_modules/.bin/biome -- the flake dev shell only provides node and pnpm,
;; not the project binaries, so PATH alone would not find it. In a project
;; without Biome installed that script exits 100, which apheleia reads as
;; "formatter not available" and leaves the buffer untouched.
;;
;; The formatter runs in a subprocess and its output is applied to the buffer
;; as a diff, so point, the mark and the scroll position survive the save.
;;
;; Enabled per mode rather than through `apheleia-global-mode': the default
;; `apheleia-mode-alist' also maps rust-ts-mode -> rustfmt, go-ts-mode ->
;; gofmt, c-mode -> clang-format and emacs-lisp-mode -> lisp-indent, and
;; format-on-save for those was never asked for. Go formats through gopls
;; on C-c f. The modes listed are the ones a Next.js project
;; actually opens; the tree-sitter variants (js-ts-mode, json-ts-mode,
;; css-ts-mode) are left out because no grammar for them is installed.
;; js-json-mode is listed separately because it is not a js-mode derivative --
;; its only parent is prog-mode -- so neither the hook nor the alist entry for
;; js-mode reaches a .json buffer. (.js opens in `javascript-mode', an alias
;; for js-mode, so that one is covered. .mjs has no auto-mode-alist entry at
;; all in Emacs 30; add one when a next.config.mjs first shows up.)
(use-package apheleia
  :ensure t
  :hook ((typescript-ts-mode tsx-ts-mode js-mode js-json-mode css-mode)
         . apheleia-mode)
  :config
  (dolist (mode '(typescript-ts-mode tsx-ts-mode js-mode js-json-mode css-mode))
    (setf (alist-get mode apheleia-mode-alist) 'biome)))

;; C-c f is bound in eglot-mode-map (above) to format through the language
;; server. In a TypeScript buffer that means tsserver's formatter, which is
;; exactly the one Biome has to replace. Dispatch instead: where apheleia is
;; on, the key runs the same formatter the save hook runs; elsewhere (Rust,
;; Go, OCaml, LaTeX, C) it keeps driving the server. The dispatch has to sit on that one
;; binding, because eglot-mode-map is a minor mode map and so takes precedence
;; over anything a major mode map could bind.
(defun my-format-buffer ()
  "Format the current buffer with apheleia, or with the LSP server.
Use apheleia when `apheleia-mode' is on in this buffer, so that the
manual command and the on-save path run the same formatter.  Fall back
to `eglot-format-buffer' otherwise.  A prefix argument is passed
through, so C-u C-c f still prompts apheleia for a formatter."
  (interactive)
  (if (bound-and-true-p apheleia-mode)
      (call-interactively #'apheleia-format-buffer)
    (call-interactively #'eglot-format-buffer)))

;; Flymake diagnostics navigation. Modern flymake ships no default keys and
;; next-error (M-g n / M-g p) is not wired to flymake here, so bind the flymake
;; jumpers under the classic C-c ! prefix (Ctrl-based; M-n would be a dead key
;; on macOS). Active only where flymake-mode is on, which here means buffers
;; eglot manages: the language server is the only diagnostics source.
(use-package flymake
  :ensure nil
  :bind (:map flymake-mode-map
              ("C-c ! n" . flymake-goto-next-error)
              ("C-c ! p" . flymake-goto-prev-error)
              ("C-c ! l" . flymake-show-buffer-diagnostics)))

;; A nixpkgs-built Emacs puts every flymake backend behind `trusted-content'.
;; In a buffer that is not declared trusted the backend is not merely skipped
;; but disabled -- "Disabling eglot-flymake-backend in FILE (untrusted
;; content)", and `Flymake:!' in the mode line -- so a TypeScript buffer gets
;; no diagnostics at all, type errors included.
;;
;; This is packaging, not a version. Upstream Emacs gates only the one backend
;; that *evaluates* what it checks, `elisp-flymake-byte-compile', whose byte
;; compilation expands macros; its own `flymake.el' has no such check, and
;; `flymake-always-safe' exists nowhere in the upstream tree. Both come from
;; nixpkgs' `CVE-2024-53920.patch', which rewrites `flymake--run-backend' to
;; gate every backend. Verified against the Emacs 31.1 source nixpkgs builds
;; from: neither name appears in it. So the Emacs on this machine, from
;; Homebrew, does not read this property at all -- the line is inert here, and
;; is set for the NixOS machine sharing this configuration.
;;
;; eglot's backend evaluates nothing; it hands over what the language server
;; has already produced, and eglot starts that server on the file without
;; consulting `trusted-content' at all. So the trust was already extended when
;; the server connected, and this override only stops flymake from refusing to
;; display the result. Declaring whole trees in `trusted-content' instead would
;; also let the elisp backend evaluate code in every third-party clone under
;; ghq root, which is a different and much larger promise.
;;
;; It matters that this runs before the backend ever does, as it does here: a
;; backend that signals goes on the buffer's disabled list and is not retried,
;; so setting the property in a session where it has already failed changes
;; nothing until `flymake-mode' is toggled or `flymake-start' runs with FORCE.
(function-put 'eglot-flymake-backend 'flymake-always-safe t)

;; AUCTeX: a full LaTeX editing environment (LaTeX-mode, compilation, math
;; input, folding). The package exposes no `auctex' feature to require, so the
;; use-package is named after a real feature it ships (`tex') while
;; `:ensure auctex' installs the package. LaTeX-mode is AUCTeX's enhanced
;; replacement for the built-in latex-mode. Skim/SyncTeX viewing and the texlab
;; LSP layer are added in later steps; this block is editing + compilation.
;; The TeX toolchain lives in a per-project nix flake, applied buffer-locally
;; by envrc -- approve it once per document tree with C-c e a (envrc-allow).
(use-package tex
  :ensure auctex
  :custom
  ;; Parse the document (and cache the parse) so completion of macros, labels,
  ;; \ref/\cite targets and environments is context-aware.
  (TeX-auto-save t)
  (TeX-parse-self t)
  ;; Ask for the master file in multi-file documents instead of guessing.
  (TeX-master nil)
  ;; Produce PDF via pdflatex, not DVI.
  (TeX-PDF-mode t)
  ;; SyncTeX forward search: correlate source -> PDF so C-c C-v jumps Skim to
  ;; the line at point. Enabling this also makes AUCTeX pass --synctex=1 to the
  ;; TeX run. (Inverse search, PDF -> source, is intentionally skipped: it would
  ;; need TeX-source-correlate-start-server plus a viewer hotkey, and the
  ;; PDF->editor click collides with the window manager.)
  (TeX-source-correlate-mode t)
  ;; View PDFs in Skim (macOS, solid SyncTeX support).
  (TeX-view-program-selection '((output-pdf "Skim")))
  :config
  ;; Skim's `displayline' does SyncTeX forward search: -b draws a reading bar
  ;; at the target line, -g keeps Skim in the background (drop -g to raise Skim
  ;; on each jump). %n line, %o output PDF, %b the source .tex.
  (add-to-list 'TeX-view-program-list
               '("Skim"
                 "/Applications/Skim.app/Contents/SharedSupport/displayline -b -g %n %o %b")))


;;; Appearance

;; Tokyo Night theme, matching the kitty terminal (bg #1a1b26 / fg #c0caf5).
(use-package tokyo-night
  :ensure t
  :config
  (load-theme 'tokyo-night :no-confirm))

;; Background transparency. 0.70 here reads like kitty's `background_opacity
;; 0.90' with the two windows side by side -- the numbers do not correspond, and
;; setting 0.90 to match kitty's looked very nearly opaque. Calibrated by eye;
;; what the two parameters multiply is evidently not the same quantity, and that
;; was not chased further.
;;
;; The built-in `alpha-background' does nothing on this macOS on its own -- tried
;; on emacs-plus 30.2, emacs-mac 30.2.50 and the stock Cocoa build of 31.1, none
;; of which render it. What makes it render is a C patch reaching the CGS APIs,
;; `frame-transparency' from the d12frosted/emacs-plus tap, carried by the Emacs
;; this config now runs on (hypatia-tile/emacs-flake; dotfiles-mac ADR 0031). So
;; these two lines are inert on an Emacs without that patch rather than wrong.
;;
;; Both parameters are needed. `ns-alpha-elements' is the patch's own, and it
;; selects what the alpha applies to; with it unset nothing is transparent
;; however low `alpha-background' goes. `ns-alpha-all' is every element -- the
;; patch also offers `ns-alpha-default', `-fringe', `-box', `-stipple',
;; `-relief' and `-glyphs' to pick from, which is where to start if the region
;; or hl-line ends up reading badly through the window.
;;
;; `default-frame-alist' rather than `set-frame-parameter', so frames made later
;; come up the same. No hook is needed: that is what the patch's README adds for
;; its blur, which sets the NSWindow backing material at frame creation time and
;; cannot be applied afterwards. Blur is deliberately left off -- transparency
;; alone is what matches the terminal.
(add-to-list 'default-frame-alist '(alpha-background . 0.70))
(add-to-list 'default-frame-alist '(ns-alpha-elements ns-alpha-all))

;; Hide the Start Screen (Splash Screen)
(setq inhibit-startup-screen t)

;; Disable menu bar, tool bar, and scroll bar.
(menu-bar-mode -1)
(tool-bar-mode -1)
(scroll-bar-mode -1)

;; Display line number
(global-display-line-numbers-mode t)

;; Hilite current cursor line
(global-hl-line-mode t)


;;; Files & editing

;; Auto-revert: keep file-visiting buffers in sync with on-disk changes made
;; by external processes -- agents (claude/codex) editing files, magit branch
;; switches, etc. Emacs otherwise only notices at the next save and warns;
;; auto-revert reloads *unmodified* buffers automatically. A buffer with unsaved
;; edits is never clobbered -- that conflict is left for manual resolution. On
;; macOS this rides kqueue file notifications, with a 5s polling fallback.
(use-package autorevert
  :ensure nil
  ;; Parked: also auto-refresh non-file buffers (Dired listings, Buffer Menu)
  ;; so a directory view reflects files an agent adds/removes. Beyond the
  ;; current need (file-buffer sync); enable if Dired staleness starts to bite.
  ;; :custom
  ;; (global-auto-revert-non-file-buffers t)
  :init
  (global-auto-revert-mode))

(add-to-list 'auto-mode-alist '("\\.foo\\'" . c-mode))
(add-to-list 'auto-mode-alist '("\\.notes\\'" . org-mode))

;; Set the default directory for auto-save files
(setq auto-save-file-name-transforms
      `((".*" , (expand-file-name "auto-save/" user-emacs-directory) t)))

;; If the auto-save directory does not exist, create it
;; since Emacs does not create it automatically unlike the backup directory.
(let ((dir (expand-file-name "auto-save/" user-emacs-directory)))
  (unless (file-exists-p dir)
    (make-directory dir t)))

;; Set the default directory for backup files
(setq backup-directory-alist
      `((".*" . ,(expand-file-name "backup/" user-emacs-directory))))

;; Use spaces instead of tabs
(setq-default indent-tabs-mode nil)

;; Visit a symlink to a version-controlled file as that file, without asking.
;; Each ghq clone's .local.org is such a link into org-notes (see Project-local
;; notes under Tools), and the default `ask' would prompt on every visit,
;; including the one `C-c c p' makes.
(setq vc-follow-symlinks t)


;;; Keybindings (global)

;; Global key tweaks for built-in commands, kept in one place. Package-specific
;; bindings live in their own use-package blocks (:bind). List every personal
;; binding with M-x describe-personal-keybindings.
(use-package emacs
  :ensure nil
  :bind (;; Plain isearch-forward, relocated from C-s (now consult-line). C-r
         ;; keeps the default isearch-backward.
         ("M-s s" . isearch-forward)
         ;; xref navigation on the default keys: M-. definitions (default,
         ;; unbound here), M-, go-back, M-? find-references. M-? had been
         ;; rebound to help-command (a pre-GUI leftover; help stays on C-h), and
         ;; M-, had been shadowed by AeroSpace's alt-comma binding -- now freed.
         ("M-," . xref-go-back)
         ("M-?" . xref-find-references)))
