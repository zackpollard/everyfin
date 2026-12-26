#include "links.h"

Links::Links(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel_ = fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)), "client/links",
                                   FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel_, OnCall, this, nullptr);
}

Links::~Links() { g_object_unref(channel_); }

void Links::Open(const std::string& address) {
  if (!is_heard_) {
    first_ = address;
    return;
  }

  g_autoptr(FlValue) value = fl_value_new_string(address.c_str());
  fl_method_channel_invoke_method(channel_, "open", value, nullptr, nullptr, nullptr);
}

void Links::OnCall(FlMethodChannel*, FlMethodCall* call, gpointer self) {
  Links* links = static_cast<Links*>(self);
  links->is_heard_ = true;
  g_autoptr(FlValue) first = links->first_.empty() ? nullptr : fl_value_new_string(links->first_.c_str());
  links->first_.clear();
  fl_method_call_respond_success(call, first, nullptr);
}
