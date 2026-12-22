// RUN: %target-swift-frontend -typecheck -I %S/Inputs/custom-modules %s -verify -verify-additional-file %S/Inputs/custom-modules/ImportAsMemberSelfIndex.h

// The 'self' index of an import-as-member function is stored in a limited
// number of bits; see ImportAsMemberStatus::MaxSelfIndex.

import ImportAsMemberSelfIndex

func use(_ s: IAMSelfIndex) {
  _ = s.lastSelfIndex
  _ = IAMSelfIndexBeyondLimit
  _ = s.beyondLimit // expected-error {{value of type 'IAMSelfIndex' has no member 'beyondLimit'}}
}
