// RUN: %empty-directory(%t)
// RUN: %host-build-swift -emit-library -o %t/%target-library-name(MacroDefinition) -module-name=MacroDefinition %S/Inputs/syntax_macro_definitions.swift -g -no-toolchain-stdlib-rpath
// RUN: %target-typecheck-verify-swift -enable-experimental-feature CodeItemMacros -enable-experimental-feature BecomeStatements -load-plugin-library %t/%target-library-name(MacroDefinition) -module-name MacroUser

// REQUIRES: swift_swift_parser
// REQUIRES: swift_feature_CodeItemMacros
// REQUIRES: swift_feature_BecomeStatements

// A code-item macro's expansion is part of the enclosing scope, so a 'defer'
// it expands to is active at a later 'become', and vice versa.

@freestanding(codeItem)
macro emit(_ code: String) = #externalMacro(module: "MacroDefinition", type: "CodeItemThatEmitsCodeMacro")

func callee(_ n: Int) -> Int { n }

func deferFromMacro(_ n: Int) -> Int {
  #emit("defer { _ = callee(n) }")
  // expected-note@-1 {{in expansion of macro 'emit' here}}
  /*
  expected-expansion@-3:3{{
    expected-note@1:1{{this 'defer' would run after the call}}
  }}
  */
  become callee(n) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
}

func becomeFromMacro(_ n: Int) -> Int {
  defer { _ = callee(n) } // expected-note {{this 'defer' would run after the call}}
  #emit("become callee(n)")
  // expected-note@-1 {{in expansion of macro 'emit' here}}
  /*
  expected-expansion@-3:3{{
    expected-error@1:1{{'become' is not supported in the scope of a 'defer' statement}}
  }}
  */
}

// A 'defer' whose scope ended inside the expansion has already run.
func finishedDeferFromMacro(_ n: Int) -> Int {
  #emit("do { defer { _ = callee(n) }; _ = callee(n) }")
  become callee(n)
}
