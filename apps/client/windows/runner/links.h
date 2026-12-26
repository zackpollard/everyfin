#ifndef RUNNER_LINKS_H_
#define RUNNER_LINKS_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <string>

// The addresses that others open with the app, for lib/platform/shared/host_links.dart.
class Links {
 public:
  explicit Links(flutter::BinaryMessenger* messenger);

  void Open(const std::string& address);

  // What this copy was started with, if that is an address.
  static std::string FindAddress();

 private:
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  // From before Dart has asked.
  std::string first_ = FindAddress();
  bool is_heard_ = false;
};

#endif  // RUNNER_LINKS_H_
