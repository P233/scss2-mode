;;; scss2-css-mode.el --- CSS entry for the scss2-mode package -*- lexical-binding: t; -*-
;; Copyright (C) 2026 Peiwen Lu
;; SPDX-License-Identifier: GPL-3.0-or-later
;; Author: Peiwen Lu <hi@peiwen.lu>
;; Assisted-by: Claude:Opus-5.5
;; Assisted-by: Codex:gpt-6-astra
;; Assisted-by: Codex:gpt-6.1-sol
;;; Commentary:
;; scss2-css-mode uses scss2-mode's modules with the parser's CSS entry, where
;; Sass syntax such as `#{' in strings stays literal.
;;; Code:
(require 'scss2)

;;;###autoload
(define-obsolete-function-alias 'css2-mode #'scss2-css-mode "1.2.0")
;;;###autoload
(define-obsolete-variable-alias 'css2-mode-hook 'scss2-css-mode-hook "1.2.0")
;;;###autoload
(define-obsolete-variable-alias 'css2-mode-map 'scss2-css-mode-map "1.2.0")

;;;###autoload
(define-derived-mode scss2-css-mode prog-mode "CSS[ts]"
  "Edit CSS with semantic completion, structural edits and Emmet."
  :syntax-table nil
  (scss2--setup 'css))

;; Code that asks `derived-mode-p' about the built-in modes treats this one alike.
(derived-mode-add-parents 'scss2-css-mode '(css-mode css-base-mode))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.css\\'" . scss2-css-mode))

(provide 'scss2-css-mode)
;;; scss2-css-mode.el ends here
