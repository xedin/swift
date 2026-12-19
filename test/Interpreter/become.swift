// RUN: %empty-directory(%t)
// RUN: %target-swiftc_driver -Xfrontend -enable-experimental-feature -Xfrontend BecomeStatements -o %t/a.out %s
// RUN: %target-codesign %t/a.out
// RUN: %target-run %t/a.out | %FileCheck %s

// The guaranteed tail call survives optimization: the optimizer does not
// inline a function that makes one into a caller, where the call would no
// longer be in tail position.

// RUN: %target-swiftc_driver -Xfrontend -enable-experimental-feature -Xfrontend BecomeStatements -O -o %t/a.out.O %s
// RUN: %target-codesign %t/a.out.O
// RUN: %target-run %t/a.out.O | %FileCheck %s

// RUN: %target-swiftc_driver -Xfrontend -enable-experimental-feature -Xfrontend BecomeStatements -Osize -o %t/a.out.Osize %s
// RUN: %target-codesign %t/a.out.Osize
// RUN: %target-run %t/a.out.Osize | %FileCheck %s

// RUN: %target-swiftc_driver -Xfrontend -enable-experimental-feature -Xfrontend BecomeStatements -O -g -o %t/a.out.Og %s
// RUN: %target-codesign %t/a.out.Og
// RUN: %target-run %t/a.out.Og | %FileCheck %s
// RUN: %target-swift-frontend -enable-experimental-feature BecomeStatements -O -sil-verify-all -emit-ir %s -o /dev/null

// REQUIRES: executable_test
// REQUIRES: swift_feature_BecomeStatements
// REQUIRES: CPU=arm64 || CPU=x86_64
// UNSUPPORTED: OS=windows-msvc

// A mutually-recursive chain of guaranteed tail calls must run in O(1) stack:
// without guaranteed TCO this would overflow long before 100 million frames.
func ping(_ n: Int) -> Int {
  if n == 0 { return 0 }
  become pong(n - 1)
}
func pong(_ n: Int) -> Int {
  if n == 0 { return 0 }
  become ping(n - 1)
}

// CHECK: 0
print(ping(100_000_000))

// Handing an owned reference to the callee, and destroying a local the call
// does not use, both happen before the jump: a mutually recursive chain that
// carries a class instance runs in O(1) stack and frees each local once.

final class Counter {
  var n: Int
  init(_ n: Int) { self.n = n }
}

final class Tracked {
  static var live = 0
  init() { Tracked.live += 1 }
  deinit { Tracked.live -= 1 }
}

typealias Step = @convention(thin) (consuming Counter) -> Int

func even(_ c: consuming Counter) -> Int {
  if c.n == 0 { return 1 }
  let scratch = Tracked()   // destroyed before the tail call
  _ = scratch
  c.n -= 1
  become odd(c)
}

func odd(_ c: consuming Counter) -> Int {
  if c.n == 0 { return 0 }
  c.n -= 1
  become steps[0](c)
}

let steps: [Step] = [even]

// CHECK: 1
print(even(Counter(10_000_000)))
// CHECK-NEXT: live: 0
print("live: \(Tracked.live)")

// Guaranteed tail calls between methods, between generic functions, through a
// class's vtable, with arguments passed on the stack and with large structs:
// each chain is ten million calls deep and runs in constant stack at -Onone,
// -O and -Osize, and with debug info.

struct Walker {
  var stride: Int

  func even(_ n: Int, _ acc: Int) -> Int {
    if n == 0 { return acc }
    become odd(n - 1, acc &+ stride)
  }

  func odd(_ n: Int, _ acc: Int) -> Int {
    if n == 0 { return acc }
    become even(n - 1, acc)
  }
}

final class Machine {
  var steps = 0

  func run(_ n: Int) -> Int {
    if n == 0 { return steps }
    steps += 1
    become self.step(n - 1)
  }

  func step(_ n: Int) -> Int {
    become run(n)
  }
}

protocol Tick { func tick() -> Int }
struct One: Tick { func tick() -> Int { 1 } }

func genericEven<T: Tick>(_ t: T, _ n: Int, _ acc: Int) -> Int {
  if n == 0 { return acc }
  become genericOdd(t, n - 1, acc &+ t.tick())
}

func genericOdd<T: Tick>(_ t: T, _ n: Int, _ acc: Int) -> Int {
  if n == 0 { return acc }
  become genericEven(t, n - 1, acc)
}

// Dispatched through the vtable: 'run' and 'step' may be overridden.
class Base {
  var count = 0
  func run(_ n: Int) -> Int {
    if n == 0 { return count }
    count += 1
    become step(n - 1)
  }
  func step(_ n: Int) -> Int {
    become run(n)
  }
}
final class Sub: Base {
  override func step(_ n: Int) -> Int {
    count += 1
    become run(n)
  }
}

// A 'super' call, which borrows 'self', alternating with the override that the
// base class's method dispatches to.
class Countdown {
  func tick(_ n: Int, _ acc: Int) -> Int {
    if n == 0 { return acc }
    become tick(n - 1, acc + 1)
  }
}
final class LoudCountdown: Countdown {
  override func tick(_ n: Int, _ acc: Int) -> Int {
    become super.tick(n, acc)
  }
}

// More arguments than fit in registers.
func manyA(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
           _ g: Int, _ h: Int, _ i: Int, _ j: Int, _ k: Int) -> Int {
  if a == 0 { return k }
  become manyB(a - 1, b, c, d, e, f, g, h, i, j, k &+ j)
}
func manyB(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
           _ g: Int, _ h: Int, _ i: Int, _ j: Int, _ k: Int) -> Int {
  become manyA(a, b, c, d, e, f, g, h, i, j, k)
}

// A struct too large to pass in registers.
struct Large { var a, b, c, d, e, f: Int }
func largeA(_ s: Large, _ n: Int) -> Int {
  if n == 0 { return s.a &+ s.f }
  become largeB(s, n - 1)
}
func largeB(_ s: Large, _ n: Int) -> Int {
  become largeA(s, n)
}

// A result returned indirectly, which each call writes straight into its
// caller's result buffer.
func indirectA<T>(_ t: T, _ n: Int) -> T {
  if n == 0 { return t }
  become indirectB(t, n - 1)
}
func indirectB<T>(_ t: T, _ n: Int) -> T {
  become indirectA(t, n)
}

// CHECK: 15000000
print(Walker(stride: 3).even(10_000_000, 0))
// CHECK-NEXT: 10000000
print(Machine().run(10_000_000))
// CHECK-NEXT: 5000000
print(genericEven(One(), 10_000_000, 0))
// CHECK-NEXT: 10000000
print(Base().run(10_000_000))
// CHECK-NEXT: 20000000
print(Sub().run(10_000_000))
// CHECK-NEXT: 10000000
print(LoudCountdown().tick(10_000_000, 0))
// CHECK-NEXT: 10000000
print(manyA(10_000_000, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0))
// CHECK-NEXT: 7
print(largeA(Large(a: 3, b: 0, c: 0, d: 0, e: 0, f: 4), 10_000_000))
// CHECK-NEXT: indirect
print(indirectA("indirect", 10_000_000))
