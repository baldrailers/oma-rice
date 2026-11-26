import Quickshell
import Quickshell.Io
import QtQuick

// __ID__: a palette provider. Type "__ID__" in the palette to use it.
// The full guide is PROVIDERS.md in ~/.config/omarchy/plugins/jaf.palette/.
// Save this file and reopen the palette to see changes.
Item {
  id: provider

  property var palette          // the palette API (see PROVIDERS.md)
  property var manifest         // provider.json
  property var settings: ({})   // providers.__ID__ in jaf-palette.json
  property string dir: ""       // this folder

  // Rows searched in plain searches too. Assign a new array to change them.
  property var rows: [
    { key: "__ID__:hello", label: "Hello from __ID__", detail: "Edit Provider.qml to change me", icon: "", tag: "__ID__" }
  ]

  // In this provider's own mode ("__ID__ …"), what to show for the text
  // after the trigger word. null shows `rows`, ranked.
  function query(q, ctx) {
    return null
  }

  // What a row does: Enter runs the first action, Ctrl+Enter the second.
  function actions(row) {
    return [
      { label: "Say hello", icon: "", run: function() { provider.palette.notify(row.label) } },
      { label: "Copy", icon: "", run: function() { provider.palette.copy(row.label) } }
    ]
  }
}
