// RUN: %target-swift-emit-silgen -verify -enable-experimental-feature BecomeStatements %s -o /dev/null
// RUN: %target-swift-frontend -emit-sil -verify -enable-experimental-feature BecomeStatements -experimental-allow-module-with-compiler-errors -sil-verify-all %s -o /dev/null

// REQUIRES: swift_feature_BecomeStatements

// Whether a result is returned indirectly is only known once its type is
// lowered, so SILGen diagnoses it. An error here stops compilation before the
// SIL diagnostic passes run, unless compilation continues despite errors.

func indirectIdentity<T>(_ t: T) -> T { t }
func callsIndirectIdentity<T>(_ t: T) -> T {
  become indirectIdentity(t) // expected-error {{'become' is not supported yet in a function whose result is returned indirectly}}
}

protocol P {}
func indirectExistential(_ p: any P) -> any P { p }
func callsIndirectExistential(_ p: any P) -> any P {
  become indirectExistential(p) // expected-error {{'become' is not supported yet in a function whose result is returned indirectly}}
}
