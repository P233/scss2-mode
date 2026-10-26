;;; check-declarations.el --- Verify runtime function declarations -*- lexical-binding: t; -*-
;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'check-declare)
(require 'cl-lib)

(let* ((root (file-name-directory
              (directory-file-name (file-name-directory load-file-name))))
       (default-directory root)
       (frontends (expand-file-name (or (getenv "SCSS2_FRONTEND_DIR") ".dependencies") root))
       (load-path load-path)
       (files (directory-files root t "\\.el\\'"))
       (warn (symbol-function 'check-declare-warn))
       (warning-count 0))
  (dolist (name '("yasnippet" "company-mode" "avy"))
    (let ((directory (expand-file-name name frontends)))
      (when (file-directory-p directory)
        (push directory load-path))))
  ;; Count warnings, not the returned errors: malformed declarations are only warned about.
  (cl-letf (((symbol-function 'check-declare-warn)
             (lambda (&rest arguments)
               (cl-incf warning-count)
               (apply warn arguments))))
    (dolist (file files)
      (check-declare-file file)))
  (when (> warning-count 0)
    (error "Declaration checks failed (%d warnings)" warning-count))
  (message "Verified check-declare for %d runtime libraries" (length files)))

;;; check-declarations.el ends here
