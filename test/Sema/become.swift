// RUN: %target-typecheck-verify-swift -enable-experimental-feature BecomeStatements -enable-experimental-feature SingleYieldFunctions -enable-builtin-module

// REQUIRES: swift_feature_BecomeStatements
// REQUIRES: swift_feature_SingleYieldFunctions

import Builtin

func callee(_ n: Int) -> Int { return n }

// 'become' cannot appear in a 'defer'.
func inDefer(_ n: Int) -> Int {
  defer {
    become callee(n) // expected-error {{'become' is not supported in a 'defer' statement}}
  }
  return 0
}

func inIfExprInDefer() -> Int {
  defer {
    let _ = if true { become callee(1) } else { 2 }
    // expected-error@-1 {{cannot use 'become' to transfer control out of 'if' expression}}
    // expected-error@-2 {{'become' is not supported in a 'defer' statement}}
  }
  return 0
}

// The innermost function decides, so a closure in a 'defer' is diagnosed as a
// closure.
func inClosureInDefer() -> Int {
  defer {
    let f: () -> Int = { become callee(1) } // expected-error {{'become' is not supported in a closure}}
    _ = f
  }
  return 0
}

// A 'defer' that is active at a 'become' would run after the call.
func inScopeOfDefer(_ n: Int) -> Int {
  defer { _ = callee(n) } // expected-note {{this 'defer' would run after the call}}
  become callee(n) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
}

func inScopeOfEnclosingDefer(_ n: Int) -> Int {
  defer { _ = callee(n) } // expected-note {{this 'defer' would run after the call}}
  if n > 0 {
    become callee(n) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
  }
  return 0
}

func inScopeOfDeferInDo(_ n: Int) -> Int {
  do {
    defer { _ = callee(n) } // expected-note {{this 'defer' would run after the call}}
    become callee(n) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
  }
}

func inScopeOfDeferInLoop(_ n: Int) -> Int {
  for i in 0..<n {
    defer { _ = callee(i) } // expected-note {{this 'defer' would run after the call}}
    if i == n - 1 {
      become callee(i) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
    }
  }
  return 0
}

// A 'defer' whose scope has already ended has run before the 'become'.
func afterDeferScope(_ n: Int) -> Int {
  do {
    defer { _ = callee(n) }
    _ = callee(n)
  }
  become callee(n)
}

// A 'defer' in another function, here a closure or a local function, belongs
// to that function.
func afterDeferInClosure(_ n: Int) -> Int {
  let f = {
    defer { _ = callee(n) }
    return callee(n)
  }
  _ = f()
  become callee(n)
}

func afterDeferInLocalFunction(_ n: Int) -> Int {
  func local() -> Int {
    defer { _ = callee(n) }
    return callee(n)
  }
  _ = local()
  become callee(n)
}

// A local function's own 'defer' is active at its own 'become'.
func inScopeOfDeferInLocalFunction(_ n: Int) -> Int {
  func local() -> Int {
    defer { _ = callee(n) } // expected-note {{this 'defer' would run after the call}}
    become callee(n) // expected-error {{'become' is not supported in the scope of a 'defer' statement}}
  }
  return local()
}

// The tail-call expression is type-checked against the function result type.
func mismatch() -> String {
  become callee(0) // expected-error {{'become' call returns 'Int', which would have to be converted to 'String' after the call}}
}

// The operand must be the call itself, with nothing applied to its result.
struct Wrapper { var value: Int }
func makeWrapper() -> Wrapper { Wrapper(value: 0) }
func memberOfResult() -> Int {
  become makeWrapper().value // expected-error {{'become' requires a function or method call}}
}

func optionalResult() -> Int? {
  become callee(0) // expected-error {{'become' call returns 'Int', which would have to be converted to 'Int?' after the call}}
}

func optionalCallee(_ n: Int) -> Int? { n }
func unwrappedResult() -> Int {
  become optionalCallee(0) // expected-error {{'become' call returns 'Int?', which would have to be converted to 'Int' after the call}}
}

func neverCallee() -> Never { fatalError() }
func neverResult() -> Int {
  become neverCallee() // expected-error {{'become' call returns 'Never', which would have to be converted to 'Int' after the call}}
}

// `become` is type-checked just like `return` in presence of overloads.
@available(*, deprecated)
func overloaded(_: Int) -> Int { 0 }
func overloaded(_: Double) -> Any { 0 }
func overloadWithoutConversion() -> Any {
  become overloaded(1) // expected-warning {{'overloaded' is deprecated}}
  // expected-error@-1 {{'become' call returns 'Int', which would have to be converted to 'Any' after the call}}
}
func overloadWithConversion() -> Any {
  return overloaded(1) // expected-warning {{'overloaded' is deprecated}}
}

func implicitlyUnwrapped() -> Int! { 0 }
func implicitlyUnwrappedResult() -> Int {
  become implicitlyUnwrapped() // expected-error {{'become' call returns 'Int?', which would have to be converted to 'Int' after the call}}
}
func implicitlyUnwrappedAsOptional() -> Int? {
  become implicitlyUnwrapped()
}

protocol P {}
struct S: P {}
func identity<T: P>(_ x: T) -> T { x }
func openedExistential(_ x: any P) -> any P {
  become identity(x) // expected-error {{'become' does not support opening or erasure of existential values}}
}

// Unlike a 'return', a 'become' doesn't infer the underlying type of an
// opaque result type: only a call returning that same opaque type matches.
func opaqueCountdown(_ n: Int) -> some P {
  if n == 0 { return S() }
  become opaqueCountdown(n - 1)
}

enum E: Error { case x }
func throwing() throws -> Int { 0 }
func forceTry() -> Int {
  become try! throwing() // expected-error {{'become' requires a function or method call}}
}
func optionalTry() -> Int? {
  become try? throwing() // expected-error {{'become' requires a function or method call}}
}

// Until the code generator can tail-call a function that propagates an error,
// a 'become' of a function whose type throws is diagnosed, even when this call
// cannot throw.
func throwingTail() throws -> Int {
  become try throwing() // expected-error {{'become' of a throwing function is not supported yet}}
}

func typedThrowing(_ n: Int) throws(E) -> Int { throw .x }
func typedThrowingTail(_ n: Int) throws(E) -> Int {
  become try typedThrowing(n) // expected-error {{'become' of a throwing function is not supported yet}}
}

func rethrowing(_ n: Int, _ f: (Int) throws -> Int) rethrows -> Int { try f(n) }
func rethrowingTail(_ n: Int, _ f: (Int) -> Int) -> Int {
  become rethrowing(n, f) // expected-error {{'become' of a throwing function is not supported yet}}
}

// A function that throws 'Never' does not throw.
func throwsNever(_ n: Int) throws(Never) -> Int { n }
func throwsNeverTail(_ n: Int) -> Int {
  become throwsNever(n)
}

// A generic callee is called with an error result even when its thrown error
// is 'Never' at this call.
func throwsGeneric<E: Error>(_ n: Int, _: E.Type) throws(E) -> Int { n }
func throwsGenericNeverTail(_ n: Int) -> Int {
  become throwsGeneric(n, Never.self) // expected-error {{'become' of a throwing function is not supported yet}}
}

// The caller resumes a function that yields after using the yielded value.
func yieldsCount(_ n: Int) -> yield Int { yield n }
func yieldsIdentity<T>(_ t: T) -> yield T { yield t }
struct Counter {
  var value = 0
  func borrowed() -> yield borrow Int { yield value }
}
func yieldingTail(_ n: Int) -> Int {
  become yieldsCount(n) // expected-error {{'become' cannot call a function that yields a value}}
}
func yieldingGenericTail(_ n: Int) -> Int {
  become yieldsIdentity(n) // expected-error {{'become' cannot call a function that yields a value}}
}
func yieldingMethodTail(_ c: Counter) -> Int {
  become c.borrowed() // expected-error {{'become' cannot call a function that yields a value}}
}
func yieldingValueTail(_ n: Int) -> Int {
  let f = yieldsCount
  become f(n) // expected-error {{'become' cannot call a function that yields a value}}
}

// An enum case is constructed, not called.
enum Choice { case one(Int) }
func enumCase(_ n: Int) -> Choice {
  become Choice.one(n) // expected-error {{'become' requires a function or method call}}
}
func implicitEnumCase(_ n: Int) -> Int? {
  become .some(n) // expected-error {{'become' requires a function or method call}}
}

// A builtin is emitted as an instruction, not called.
func builtin(_ a: Builtin.Int64, _ b: Builtin.Int64) -> Builtin.Int64 {
  become Builtin.add_Int64(a, b) // expected-error {{'become' requires a function or method call}}
}

func asyncCallee() async -> Int { 0 }
func inAsync() async -> Int {
  become await asyncCallee() // expected-error {{'become' is not supported in an 'async' function}}
}

@_transparent
func transparent(_ n: Int) -> Int {
  become callee(n) // expected-error {{'become' is not supported in a '@_transparent' function}}
}

struct HasAccessors {
  var n: Int
  var computed: Int {
    become callee(n) // expected-error {{'become' is not supported in an accessor}}
  }
  subscript(i: Int) -> Int {
    become callee(i) // expected-error {{'become' is not supported in an accessor}}
  }
  init(x: Int) {
    n = x
    become callee(x) // expected-error {{'become' is not supported in an initializer}}
  }
  init(y: Int) {
    n = y
    let _ = if true { become callee(y) } else { 2 }
    // expected-error@-1 {{cannot use 'become' to transfer control out of 'if' expression}}
    // expected-error@-2 {{'become' is not supported in an initializer}}
  }
}

final class HasDeinit {
  deinit {
    let _ = if true { become callee(1) } else { 2 }
    // expected-error@-1 {{cannot use 'become' to transfer control out of 'if' expression}}
    // expected-error@-2 {{'become' is not supported in a deinitializer}}
    become voidCallee() // expected-error {{'become' is not supported in a deinitializer}}
  }
}
func voidCallee() {}

func inClosure() -> Int {
  let f: () -> Int = {
    become callee(1) // expected-error {{'become' is not supported in a closure}}
  }
  return f()
}

func inIfExprInsideClosure() -> Int {
  let f: () -> Int = {
    if true {
      become callee(1) // expected-error {{'become' is not supported in a closure}}
    } else {
      0
    }
  }
  return f()
}

func inMultiStmtClosure() -> Int {
  let f: () -> Int = {
    let x = 1
    become callee(x) // expected-error {{'become' is not supported in a closure}}
  }
  let g = {
    let x = 1
    become callee(x) // expected-error {{'become' is not supported in a closure}}
  }
  let h: () -> Int = {
    let s = "not an int"
    become callee(s)
    // expected-error@-1 {{'become' is not supported in a closure}}
    // expected-error@-2 {{cannot convert value of type 'String' to expected argument type 'Int'}}
  }
  return f() + g() + h()
}

// Unlike an implied closure result, the call's result isn't converted to 'Void'.
func takesVoid(_: () -> Void) {}
func inClosureWithResultConversion() {
  let _: () -> Void = {
    become callee(1)
    // expected-error@-1 {{'become' is not supported in a closure}}
    // expected-error@-2 {{'become' call returns 'Int', which would have to be converted to 'Void' after the call}}
  }
  takesVoid {
    become callee(1)
    // expected-error@-1 {{'become' is not supported in a closure}}
    // expected-error@-2 {{'become' call returns 'Int', which would have to be converted to 'Void' after the call}}
  }
  let _: () -> Void = {
    let x = 1
    become callee(x)
    // expected-error@-1 {{'become' is not supported in a closure}}
    // expected-error@-2 {{'become' call returns 'Int', which would have to be converted to 'Void' after the call}}
  }
  let _: () -> Int? = {
    become callee(1)
    // expected-error@-1 {{'become' is not supported in a closure}}
  }
  let _: () -> Void = {
    become voidOrInt() // expected-error {{'become' is not supported in a closure}}
  }
}

// A 'become' determines the closure's result type like a 'return' does.
func becomeInfersClosureResult() {
  let f = { (b: Bool) in
    if b {
      become optionalCallee(1) // expected-error {{'become' is not supported in a closure}}
    }
    return 2 as Int
  }
  let _: (Bool) -> Int? = f
  let g = { (b: Bool) in
    if b { return 1 as Int }
    become optionalCallee(2)
    // expected-error@-1 {{'become' is not supported in a closure}}
    // expected-error@-2 {{'become' call returns 'Int?', which would have to be converted to 'Int' after the call}}
  }
  _ = g
}

func inIfSwitchExpr(_ cond: Bool) -> Int {
  let a = if cond {
    become callee(1) // expected-error {{cannot use 'become' to transfer control out of 'if' expression}}
  } else {
    2
  }
  let b = switch cond {
  case true:
    become callee(1) // expected-error {{cannot use 'become' to transfer control out of 'switch' expression}}
  case false:
    2
  }
  return a + b
}

// Nested functions are functions.
func outer(_ n: Int) -> Int {
  func inner(_ m: Int) -> Int {
    become callee(m)
  }
  return inner(n)
}

// The operand is evaluated, including nested calls, before the tail call.
func nestedCall(_ n: Int) -> Int {
  become callee(callee(n))
}

func optionalChain(_ w: Wrapper?) -> Int? {
  become w?.method() // expected-error {{'become' requires a function or method call}}
}
extension Wrapper {
  func method() -> Int { value }
}

func notAFunction(_ n: Int) -> Int {
  become (n) // expected-error {{'become' requires a function or method call}}
}

func voidFunction(_ n: Int) {
  become callee(n) // expected-error {{'become' call returns 'Int', which would have to be converted to '()' after the call}}
}

func voidOrInt() -> Int { 0 }
func voidOrInt() {}
func voidFunctionPicksVoidOverload() {
  become voidOrInt()
}

let _ = if true { become callee(1) } else { 2 }
// expected-error@-1 {{'become' is not supported outside of function or method body}}
// expected-error@-2 {{cannot use 'become' to transfer control out of 'if' expression}}
