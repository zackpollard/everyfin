#ifndef RUNNER_LINKS_H_
#define RUNNER_LINKS_H_

#include <flutter_linux/flutter_linux.h>

#include <string>

// The addresses that others open with the app, for lib/platform/shared/host_links.dart.
class Links {
 public:
  explicit Links(FlView* view);
  ~Links();

  void Open(const std::string& address);

 private:
  static void OnCall(FlMethodChannel*, FlMethodCall* call, gpointer self);

  FlMethodChannel* channel_;
  // From before Dart has asked.
  std::string first_;
  bool is_heard_ = false;
};

#endif  // RUNNER_LINKS_H_
