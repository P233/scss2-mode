;;; scss2-grammar.el --- Load the bundled CSS/SCSS grammar -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Peiwen Lu
;; SPDX-License-Identifier: GPL-3.0-or-later
;; Author: Peiwen Lu <hi@peiwen.lu>
;; Assisted-by: Claude:Opus-5.5
;; Assisted-by: Codex:gpt-6-astra
;; Assisted-by: Codex:gpt-6.1-sol

;;; Commentary:

;; The package owns its grammar source and language identities.  Native output
;; belongs to a content-addressed user cache, never to the package directory.
;; Compilation is local and synchronous; no grammar is fetched at runtime.

;;; Code:

(require 'json)
(require 'treesit)
(require 'subr-x)

(defgroup scss2 nil
  "CSS and SCSS editing with a bundled grammar."
  :group 'languages)

(defconst scss2-grammar-directory
  (expand-file-name "vendor/tree-sitter-scss/"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "Directory containing the package's grammar source and highlight query.")

(defconst scss2-grammar--content-id
  (let ((identity
         (with-temp-buffer
           (insert-file-contents
            (expand-file-name "manifest.json" scss2-grammar-directory))
           (alist-get 'contentId (json-parse-buffer :object-type 'alist)))))
    (unless (and (stringp identity)
                 (string-match-p "\\`[0-9a-f]\\{64\\}\\'" identity))
      (error "Invalid bundled scss2-mode grammar manifest"))
    identity)
  "Content identity of the bundled native grammar sources.")

(defcustom scss2-grammar-cache-directory
  (expand-file-name "tree-sitter/scss2-mode/" user-emacs-directory)
  "Root directory for native libraries built from the bundled grammar.
Each source identity and platform has its own subdirectory.  The package
directory can be read-only.  Compilation runs the CC environment variable,
split like a shell command such as \"ccache cc\", or cc when CC is unset."
  :type 'directory
  :group 'scss2)

(defvar scss2-grammar--attempts nil
  "Library and compiler pairs this session built or tried to rebuild.
A rebuild follows a failed load.  Each compiler is the value of
`scss2-grammar--compiler', so a changed CC, or another program found
for it, allows another attempt.")

(defun scss2-grammar--compiler ()
  "Return the compiler as (COMMAND PROGRAM . ARGUMENTS).
COMMAND is the CC environment variable, or cc, split like a shell command;
PROGRAM is the file that `executable-find' returns for its first word, or nil."
  (let* ((command (or (getenv "CC") "cc"))
         (words (split-string-shell-command command)))
    (cons command (cons (and words (executable-find (car words))) (cdr words)))))

(defun scss2-grammar--library-base ()
  "Return the private library base name for the bundled source."
  (concat "libtree-sitter-scss2-" (substring scss2-grammar--content-id 0 16)))

(defun scss2-grammar-language (dialect)
  "Return the private Tree-sitter language for DIALECT, css or scss.
Register its C entry point without loading or building a native library.
The source identity avoids sharing Emacs's language cache with other
SCSS grammars or a different version of this package."
  (unless (memq dialect '(css scss))
    (error "Unknown stylesheet dialect: %S" dialect))
  (let ((language
         (intern (format "scss2-%s-%s" dialect
                         (substring scss2-grammar--content-id 0 16))))
        (base (expand-file-name (scss2-grammar--library-base)
                                (scss2-grammar--cache-path))))
    ;; Parsers reload through this persistent mapping; name the file where Emacs looks first.
    (setf (alist-get language treesit-load-name-override-list)
          (list (if treesit-extra-load-path
                    base
                  (file-relative-name
                   base (expand-file-name "tree-sitter/" user-emacs-directory)))
                (if (eq dialect 'css)
                    "tree_sitter_stylesheet_css"
                  "tree_sitter_scss")))
    language))

(defun scss2-grammar--cache-path ()
  "Return the native output directory for this source and platform."
  (expand-file-name
   (concat scss2-grammar--content-id "/" system-configuration "/")
   scss2-grammar-cache-directory))

(defun scss2-grammar--library-file ()
  "Return the cached native library file name."
  (expand-file-name
   (concat (scss2-grammar--library-base)
           ;; Emacs tries .so before .dylib on macOS.
           (if (eq system-type 'windows-nt) ".dll" ".so"))
   (scss2-grammar--cache-path)))

(defun scss2-grammar--library-present-p (library)
  "Whether LIBRARY is a nonempty regular file."
  (let ((attributes (file-attributes library)))
    (and attributes (null (file-attribute-type attributes))
         (> (file-attribute-size attributes) 0))))

(defun scss2-grammar--compile (library)
  "Build bundled sources and atomically publish LIBRARY on success."
  (pcase-let* ((`(,command ,compiler . ,arguments) (scss2-grammar--compiler))
               (source (expand-file-name "src/" scss2-grammar-directory))
               ;; The visiting buffer's directory may not exist yet.
               (default-directory (file-name-directory library)))
    (unless compiler
      (user-error "The scss2-mode package needs a C compiler; cannot find %S; install cc or set CC"
                  command))
    (make-directory (file-name-directory library) t)
    (let ((temporary (make-temp-file
                      (expand-file-name ".compile-" (file-name-directory library))
                      nil (file-name-extension library t)))
          (progress "Compiling the bundled scss2-mode grammar..."))
      (message "%s" progress)
      (unwind-protect
          (with-temp-buffer
            (let ((status
                   (condition-case failure
                       (apply #'call-process compiler nil t nil
                              (append arguments
                                      (list "-std=c11" "-O2" "-fPIC"
                                            (if (eq system-type 'darwin) "-dynamiclib" "-shared")
                                            "-I" source
                                            (expand-file-name "parser.c" source)
                                            (expand-file-name "scanner.c" source)
                                            "-o" temporary)))
                     (file-error
                      (user-error "Could not run the scss2-mode compiler: %s"
                                  (error-message-string failure))))))
              (unless (eq status 0)
                (user-error "Could not compile the bundled scss2-mode grammar (%s):\n%s"
                            status (string-trim (buffer-string))))
              (unless (scss2-grammar--library-present-p temporary)
                (user-error "The scss2-mode compiler succeeded but produced no native library:\n%s"
                            (string-trim (buffer-string))))
              (rename-file temporary library t)
              (message "%sdone" progress)))
        (when (file-exists-p temporary)
          (delete-file temporary))))))

(defun scss2-grammar-ensure (dialect)
  "Build and load the bundled grammar for DIALECT, then return its language.
Existing native output is reused and loaded to verify it.  A failed build
publishes nothing.  A library that cannot load is rebuilt once per session
and compiler; when the rebuild fails or still cannot load, the error
reports the runtime's load diagnostic."
  (unless (treesit-available-p)
    (user-error "The scss2-mode package requires Emacs built with Tree-sitter support"))
  (let* ((language (scss2-grammar-language dialect))
         (library (scss2-grammar--library-file)))
    (unless (scss2-grammar--library-present-p library)
      (scss2-grammar--compile library)
      (add-to-list 'scss2-grammar--attempts (cons library (scss2-grammar--compiler))))
    (let ((availability (treesit-language-available-p language t)))
      (unless (car availability)
        (let ((attempt (cons library (scss2-grammar--compiler))))
          ;; A cached library may come from another architecture, libc or toolchain.
          (unless (member attempt scss2-grammar--attempts)
            (condition-case failure
                (scss2-grammar--compile library)
              (error
               ;; A failed rebuild must not rerun in every buffer; an interrupted one may.
               (add-to-list 'scss2-grammar--attempts attempt)
               (user-error "Cannot load the bundled scss2-mode grammar at %s: %S; rebuilding it failed: %s"
                           library (cdr availability) (error-message-string failure))))
            (add-to-list 'scss2-grammar--attempts attempt)
            (setq availability (treesit-language-available-p language t)))
          (unless (car availability)
            (user-error "Cannot load the bundled scss2-mode grammar at %s: %S; set CC to a compiler that builds for this Emacs (now %S)"
                        library (cdr availability) (cadr attempt))))))
    language))

(provide 'scss2-grammar)
;;; scss2-grammar.el ends here
