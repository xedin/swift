// RUN: %target-swift-frontend -emit-sil -O -sil-verify-all -enable-experimental-feature BecomeStatements %s -o /dev/null
// RUN: %target-swift-frontend -emit-sil -sil-verify-all -enable-experimental-feature BecomeStatements %s | %FileCheck %s

// REQUIRES: swift_feature_BecomeStatements

// A 'become' ends the caller's lifetimes before the call. What the call does
// not use is destroyed and deallocated first (see become_lifetimes_diagnostics
// for what cannot be).

final class C { var x = 0 }
struct S { var c: C; var n: Int }
struct NC: ~Copyable { var n: Int }

func takeInt(_ n: Int) -> Int { n }
func takeOwned(_ c: consuming C) -> Int { 0 }
func takeBorrowed(_ c: borrowing C) -> Int { 0 }
func takeInout(_ s: inout S) -> Int { 0 }
func takeNC(_ nc: consuming NC) -> Int { nc.n }

// A local variable's storage is deallocated before the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes12localVarTrivyS2iF
// CHECK: dealloc_stack
// CHECK-NEXT: apply [musttail]
// CHECK-NEXT: return
func localVarTriv(_ n: Int) -> Int {
  var k = n
  k += 1
  become takeInt(k)
}

// Forwarding a 'consuming' parameter hands its ownership to the callee.
// CHECK-LABEL: sil hidden @$s16become_lifetimes16consumingForwardySiAA1CCnF
// CHECK: apply [musttail]
// CHECK-NEXT: return
func consumingForward(_ c: consuming C) -> Int {
  become takeOwned(c)
}

func explicitConsume(_ c: consuming C) -> Int {
  become takeOwned(consume c)
}

// A borrowed parameter belongs to the caller's caller and outlives the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes13borrowForwardySiAA1CCF
// CHECK: apply [musttail]
// CHECK-NEXT: return
func borrowForward(_ c: C) -> Int {
  become takeBorrowed(c)
}

// A local handed to the callee: its copy and destroy become a move, and the
// parameter the call does not use is destroyed before the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes14localToConsumeySiAA1CCnF
// CHECK: [[C:%.*]] = apply {{%.*}}({{%.*}}) : $@convention(method) (@thick C.Type) -> @owned C
// CHECK: destroy_addr
// CHECK: dealloc_stack
// CHECK-NEXT: apply [musttail] {{%.*}}([[C]])
// CHECK-NEXT: return
func localToConsume(_ unused: consuming C) -> Int {
  let c = C()
  become takeOwned(c)
}

func localVarToConsume(_ unused: consuming C) -> Int {
  var c = C()
  c = C()
  become takeOwned(c)
}

// A local the call does not use is destroyed before the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes11unusedLocalyS2iF
// CHECK: strong_release
// CHECK-NEXT: apply [musttail]
// CHECK-NEXT: return
func unusedLocal(_ n: Int) -> Int {
  let c = C()
  c.x = n
  become takeInt(c.x)
}

// Forwarding an 'inout' parameter keeps its static access open across the
// call; the end of a static access emits no code.
// CHECK-LABEL: sil hidden @$s16become_lifetimes12inoutForwardySiAA1SVzF
// CHECK: [[ACCESS:%.*]] = begin_access [modify] [static] %0
// CHECK: apply [musttail] {{%.*}}([[ACCESS]])
// CHECK-NEXT: end_access [[ACCESS]]
// CHECK-NEXT: return
func inoutForward(_ s: inout S) -> Int {
  become takeInout(&s)
}

// A noncopyable value is consumed by the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes14noncopyableFwdySiAA2NCVnF
// CHECK: apply [musttail]
// CHECK-NEXT: return
func noncopyableFwd(_ nc: consuming NC) -> Int {
  var nc = nc
  nc.n += 1
  become takeNC(nc)
}

// The return paths that do not tail call keep their cleanups.
// CHECK-LABEL: sil hidden @$s16become_lifetimes9earlyExitySiAA1CCnF
// CHECK: apply [musttail]
// CHECK-NEXT: br bb
// CHECK: return
func earlyExit(_ c: consuming C) -> Int {
  let scratch = C()
  if c.x == 0 { return scratch.x }
  become takeOwned(c)
}

// CHECK-LABEL: sil hidden @$s16become_lifetimes9tupleTailySi_SitSiF
// CHECK: apply [musttail]
func tupleResult(_ n: Int) -> (Int, Int) { (n, n) }
func tupleTail(_ n: Int) -> (Int, Int) {
  become tupleResult(n)
}

let globalC = C()
final class Holder {
  let item = C()
}

// Borrowing a 'let' global or an immutable property of an outliving parameter
// needs no retain or post-call release because the storage outlives the call.
// CHECK-LABEL: sil hidden @$s16become_lifetimes15borrowGlobalLetySiAA1CCF
// CHECK-NOT: strong_retain
// CHECK-NOT: strong_release
// CHECK: apply [musttail]
// CHECK-NEXT: return
func borrowGlobalLet(_ unused: C) -> Int {
  become takeBorrowed(globalC)
}

// CHECK-LABEL: sil hidden @$s16become_lifetimes20borrowImmutableFieldySiAA6HolderC_AA1CCtF
// CHECK-NOT: strong_retain
// CHECK-NOT: strong_release
// CHECK: apply [musttail]
// CHECK-NEXT: return
func borrowHolderAndItem(_ h: Holder, _ c: C) -> Int { c.x }
func borrowImmutableField(_ h: Holder, _ unused: C) -> Int {
  become borrowHolderAndItem(h, h.item)
}

// A 'super' call passes a copy of 'self', upcast. The call borrows 'self'
// itself instead, which outlives the call, so no copy is made.
class Base {
  func m(_ n: Int) -> Int { n }
}
// CHECK-LABEL: sil hidden @$s16become_lifetimes7DerivedC1myS2iF
// CHECK-NOT: strong_retain
// CHECK-NOT: strong_release
// CHECK: [[BASE:%.*]] = upcast %1 to $Base
// CHECK-NOT: strong_retain
// CHECK: apply [musttail] {{%.*}}(%0, [[BASE]])
// CHECK-NEXT: return
final class Derived: Base {
  override func m(_ n: Int) -> Int { become super.m(n) }
}

class GenericBase<T> {
  func m(_ n: Int) -> Int { n }
}
// CHECK-LABEL: sil hidden @$s16become_lifetimes14GenericDerivedC1myS2iF
// CHECK-NOT: strong_retain
// CHECK-NOT: strong_release
// CHECK: [[BASE:%.*]] = upcast %1 to $GenericBase<T>
// CHECK-NOT: strong_retain
// CHECK: apply [musttail] {{%.*}}<T>(%0, [[BASE]])
// CHECK-NEXT: return
final class GenericDerived<T>: GenericBase<T> {
  override func m(_ n: Int) -> Int { become super.m(n) }
}
