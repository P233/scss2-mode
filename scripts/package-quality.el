;;; package-quality.el --- Verify runtime package quality -*- lexical-binding: t; -*-
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'check-declare)
(require 'checkdoc)
(require 'cl-lib)
(require 'package)

(let* ((root (file-name-directory
              (directory-file-name (file-name-directory load-file-name))))
       (default-directory root)
       (frontends (expand-file-name (or (getenv "SCSS2_FRONTEND_DIR") ".dependencies") root))
       (dependency (expand-file-name (or (getenv "SCSS2_EMMET2_DIR") "../emmet2-mode") root))
       (checker (expand-file-name (or (getenv "SCSS2_PACKAGE_LINT_DIR")
                                      (expand-file-name "package-lint" frontends)) root))
       (load-path (append (list root dependency checker) load-path))
       ;; Skip the autoload and descriptor files that package.el and package-vc generate in a checkout.
       (files (cl-remove-if (lambda (file) (string-match-p "-\\(?:autoloads\\|pkg\\)\\.el\\'" file))
                            (directory-files root t "\\.el\\'"))))
  (dolist (name '("yasnippet" "company-mode" "avy"))
    (let ((directory (expand-file-name name frontends)))
      (when (file-directory-p directory)
        (push directory load-path))))
  (require 'package-lint)
  (let ((package-lint-main-file (expand-file-name "scss2-mode.el" root))
        ;; Match melpazoid's prose checks.
        (sentence-end-double-space nil)
        (checkdoc-proper-noun-list nil)
        (checkdoc-verb-check-experimental-flag nil)
        (package-alist nil)
        (package-archive-contents nil)
        failures)
    ;; Register real checkout metadata so offline lint checks the dependency's actual version.
    (with-temp-buffer
      (insert-file-contents (expand-file-name "emmet2-mode.el" dependency))
      (let ((descriptor (package-buffer-info)))
        (push (list (package-desc-name descriptor) descriptor) package-alist)))
    (dolist (file files)
      (with-temp-buffer
        (insert-file-contents file)
        (setq buffer-file-name file)
        (emacs-lisp-mode)
        (dolist (diagnostic (package-lint-buffer))
          (push (list (file-name-nondirectory file) 'package-lint diagnostic) failures))
        (let ((checkdoc-create-error-function
               (lambda (text start _end &optional _unfixable)
                 (push (list (file-name-nondirectory file) 'checkdoc
                             (line-number-at-pos start) text) failures)
                 nil)))
          (checkdoc-current-buffer t))
        ;; Collect warnings, not the returned errors: malformed declarations are only warned about.
        (let ((warn (symbol-function 'check-declare-warn)))
          (cl-letf (((symbol-function 'check-declare-warn)
                     (lambda (&rest arguments)
                       (push (list (file-name-nondirectory file) 'check-declare
                                   (nth 1 arguments) (nth 3 arguments))
                             failures)
                       (apply warn arguments))))
            (check-declare-file file)))))
    (dolist (failure (nreverse failures)) (message "%S" failure))
    (when failures (error "Package quality checks failed"))
    (message "Verified package-lint, checkdoc and check-declare for %d runtime libraries"
             (length files))))

;;; package-quality.el ends here
