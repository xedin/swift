// RUN: %target-swift-frontend -emit-sil -verify -enable-experimental-feature BecomeStatements %s -o /dev/null
// RUN: %target-swift-frontend -emit-sil -O -verify -enable-experimental-feature BecomeStatements %s -o /dev/null

// REQUIRES: swift_feature_BecomeStatements

// A call that needs something from the caller's frame to outlive it, or code
// that would have to run after it, cannot be a guaranteed tail call. The same
// diagnostics are produced at every optimization level.

final class C { var x = 0 }

func takeC(_ c: C) -> Int { 0 }
func takeInoutInt(_ n: inout Int) -> Int { 0 }

// A local passed to a borrowing parameter.
func localToBorrowed(_ c0: C) -> Int {
  let c = C()
  become takeC(c)
  // expected-error@-1 {{'become' cannot guarantee a tail call because the call borrows a value that the caller owns}}
  // expected-note@-2 {{pass the value to a 'consuming' parameter so that the callee owns it}}
}

// A local variable passed 'inout'.
func localInout(_ n: inout Int) -> Int {
  var k = n
  become takeInoutInt(&k)
  // expected-error@-1 {{'become' cannot guarantee a tail call because the call borrows a value that the caller owns}}
  // expected-note@-2 {{pass the value to a 'consuming' parameter so that the callee owns it}}
}

// A stored property of a class instance is accessed with a dynamic
// exclusivity check, which runs when the access ends.
func classFieldInout(_ n: inout Int) -> Int {
  let c = C()
  become takeInoutInt(&c.x)
  // expected-error@-1 {{'become' cannot guarantee a tail call because code must run after the call returns}}
  // expected-note@-2 {{the access to an 'inout' global variable, class property, computed property, or subscript ends after the call returns}}
}

// A global passed 'inout' is checked for exclusivity when the access ends.
var global = 0
func dynamicAccess(_ n: inout Int) -> Int {
  become takeInoutInt(&global)
  // expected-error@-1 {{'become' cannot guarantee a tail call because code must run after the call returns}}
  // expected-note@-2 {{the access to an 'inout' global variable, class property, computed property, or subscript ends after the call returns}}
}

// A computed property passed 'inout' calls its setter after the call.
var computed: Int {
  get { global }
  set { global = newValue }
}
func computedPropertyInout(_ n: inout Int) -> Int {
  become takeInoutInt(&computed)
  // expected-error@-1 {{'become' cannot guarantee a tail call because code must run after the call returns}}
  // expected-note@-2 {{the access to an 'inout' global variable, class property, computed property, or subscript ends after the call returns}}
}

// Forwarding the caller's own 'inout' parameter needs nothing after the call.
func staticAccess(_ n: inout Int) -> Int {
  become takeInoutInt(&n)
}

// A value of an address-only type that the caller owns is in the caller's
// frame, which the callee would reuse.
func addressOnlyIdentity<T>(_ t: T) -> T { t }
func addressOnlyInoutIdentity<T>(_ t: inout T) -> T { t }
func addressOnlyConsumingIdentity<T>(_ t: consuming T) -> T { t }

func localAddressOnly<T>(_ t: T) -> T {
  let local = t
  become addressOnlyIdentity(local)
  // expected-error@-1 {{'become' cannot guarantee a tail call because the call borrows a value that the caller owns}}
  // expected-note@-2 {{pass the value to a 'consuming' parameter so that the callee owns it}}
}

func localAddressOnlyInout<T>(_ t: T) -> T {
  var local = t
  become addressOnlyInoutIdentity(&local)
  // expected-error@-1 {{'become' cannot guarantee a tail call because the call borrows a value that the caller owns}}
  // expected-note@-2 {{pass the value to a 'consuming' parameter so that the callee owns it}}
}

// TODO(diagnostics): The note is wrong here, shouldn't suggest `consuming` parameter
func consumingAddressOnly<T>(_ t: consuming T) -> T {
  become addressOnlyConsumingIdentity(consume t)
  // expected-error@-1 {{'become' cannot guarantee a tail call because the call borrows a value that the caller owns}}
  // expected-note@-2 {{pass the value to a 'consuming' parameter so that the callee owns it}}
}

// Forwarding the caller's own address-only parameters, borrowed or 'inout',
// needs nothing from its frame.
func forwardAddressOnly<T>(_ t: T) -> T {
  become addressOnlyIdentity(t)
}
func forwardAddressOnlyInout<T>(_ t: inout T) -> T {
  become addressOnlyInoutIdentity(&t)
}
