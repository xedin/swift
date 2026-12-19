// RUN: %target-swift-emit-silgen -enable-experimental-feature BecomeStatements %s | %FileCheck %s

// REQUIRES: swift_feature_BecomeStatements

func pong(_ n: Int) -> Int { return n }

// A 'become' lowers to an 'apply [musttail]' that is immediately followed by
// the return (modulo markers like 'end_formal_scope' that lower to no machine
// code).
// CHECK-LABEL: sil hidden [ossa] @$s6become4pingyS2iF
// CHECK: [[R:%.*]] = apply [musttail] {{.*}} : $@convention(thin) (Int) -> Int
// CHECK-NEXT: end_formal_scope
// CHECK-NEXT: return [[R]]
func ping(_ n: Int) -> Int {
  become pong(n)
}

// A callee that throws 'Never' is called without an error result, which is
// what lets Sema accept it.
func neverThrows(_ n: Int) throws(Never) -> Int { return n }

// CHECK-LABEL: sil hidden [ossa] @$s6become16callsNeverThrowsyS2iF
// CHECK: [[R:%.*]] = apply [musttail] {{.*}} : $@convention(thin) (Int) -> Int
// CHECK-NEXT: end_formal_scope
// CHECK-NEXT: return [[R]]
func callsNeverThrows(_ n: Int) -> Int {
  become neverThrows(n)
}

let neverThrowingTable: [@convention(thin) (Int) throws(Never) -> Int] = []

// CHECK-LABEL: sil hidden [ossa] @$s6become23callsNeverThrowingValueyS2iF
// CHECK: [[R:%.*]] = apply [musttail] {{.*}} : $@convention(thin) (Int) -> Int
// CHECK: return [[R]]
func callsNeverThrowingValue(_ n: Int) -> Int {
  become neverThrowingTable[0](n)
}

func indirectIdentity<T>(_ t: T) -> T { return t }

// A result returned indirectly is written by the callee straight into the
// caller's own result buffer.
// CHECK-LABEL: sil hidden [ossa] @$s6become21callsIndirectIdentityyxxlF
// CHECK: bb0([[OUT:%.*]] : $*T, [[T:%.*]] : $*T):
// CHECK: apply [musttail] {{%.*}}<T>([[OUT]], [[T]])
// CHECK-NEXT: end_formal_scope [[T]]
// CHECK-NEXT: [[VOID:%.*]] = tuple ()
// CHECK-NEXT: return [[VOID]]
func callsIndirectIdentity<T>(_ t: T) -> T {
  become indirectIdentity(t)
}
