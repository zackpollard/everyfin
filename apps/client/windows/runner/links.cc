#include "links.h"

#include <flutter/standard_method_codec.h>

#include <cstdlib>
#include <filesystem>
#include <memory>

namespace {

// The installer tells Windows whose addresses with this are.
constexpr char kScheme[] = "everyfin:";

}  // namespace

Links::Links(flutter::BinaryMessenger* messenger)
    : channel_(messenger, "client/links", &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const auto&, auto result) {
    is_heard_ = true;
    if (first_.empty()) {
      result->Success();
    } else {
      result->Success(flutter::EncodableValue(first_));
    }
    first_.clear();
  });
}

void Links::Open(const std::string& address) {
  if (is_heard_) {
    channel_.InvokeMethod("open", std::make_unique<flutter::EncodableValue>(address));
  } else {
    first_ = address;
  }
}

std::string Links::FindAddress() {
  const std::string said = __argc > 1 ? std::filesystem::path(__wargv[1]).u8string() : std::string();
  return said.rfind(kScheme, 0) == 0 ? said : std::string();
}
