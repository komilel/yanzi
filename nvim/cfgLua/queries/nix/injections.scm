; extends

; Match NVF's Lua callbacks without requiring a comment on every string.
((apply_expression
  function: (_) @_lua_fn
  argument: [
    (string_expression (string_fragment) @injection.content)
    (indented_string_expression (string_fragment) @injection.content)
  ])
  (#lua-match? @_lua_fn "^lib%.generators%.mkLuaInline$")
  (#set! injection.language "lua"))

; Nixpkgs overrides commonly append shell to an inherited phase or hook.
((binding
  attrpath: (attrpath attr: (identifier) @_hook .)
  expression: (binary_expression
    operator: "+"
    right: [
      (string_expression (string_fragment) @injection.content)
      (indented_string_expression (string_fragment) @injection.content)
    ]))
  (#match? @_hook "^(pre[A-Z][A-Za-z]*|post[A-Z][A-Za-z]*|[A-Za-z]+Phase)$")
  (#set! injection.language "bash")
  (#set! injection.combined))
