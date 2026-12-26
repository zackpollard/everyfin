using System.Collections.Generic;
using System.Linq;
using Tizen.Applications;
using Tizen.Flutter.Embedding;

namespace Runner
{
    /// <summary>What other apps want to have opened, for `lib/platform/tizen/tizen_links.dart`.</summary>
    internal class Links
    {
        /// <summary>Where Samsung's own start page has it for every app.</summary>
        private const string Payload = "PAYLOAD";

        private readonly MethodChannel channel = new MethodChannel("client/links");

        /// <summary>From before Dart has asked.</summary>
        private string first;
        private bool isHeard;

        public Links()
        {
            channel.SetMethodCallHandler(_ =>
            {
                isHeard = true;
                object wish = first;
                first = null;
                return wish;
            });
        }

        public void Open(AppControl control)
        {
            AppControl.ExtraDataCollection data = control.ExtraData;
            if (!data.GetKeys().Contains(Payload))
            {
                return;
            }

            string wish = data.IsCollection(Payload)
                ? data.Get<IEnumerable<string>>(Payload).FirstOrDefault() ?? ""
                : data.Get<string>(Payload);
            if (isHeard)
            {
                channel.InvokeMethod("open", wish);
            }
            else
            {
                first = wish;
            }
        }
    }
}
