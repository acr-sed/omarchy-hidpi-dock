import QtQuick

Item {
  id: icon
  required property var sources
  required property string label
  required property string identity
  required property real scaleFactor
  property int candidate: 0
  onSourcesChanged: candidate = 0

  Rectangle {
    anchors.fill: parent
    anchors.margins: 2
    radius: width * 0.23
    visible: art.status !== Image.Ready
    color: {
      var hash = 0
      for (var c of icon.identity) hash = (Math.imul(hash, 31) + c.charCodeAt(0)) | 0
      return Qt.hsla((hash >>> 0) % 360 / 360, 0.53, 0.34, 1)
    }
    Text {
      anchors.centerIn: parent
      text: {
        var words = icon.label.trim().split(/[\s._-]+/).filter(Boolean)
        if (!words.length) return "•"
        return (words[0][0] + (words.length > 1 ? words[1][0] : words[0].slice(1, 2))).toUpperCase()
      }
      color: "white"
      font.pixelSize: parent.height * 0.45
      font.bold: true
      textFormat: Text.PlainText
    }
  }
  Image {
    id: art
    anchors.fill: parent
    source: icon.sources[icon.candidate] || ""
    sourceSize.width: Math.ceil(width * icon.scaleFactor)
    sourceSize.height: Math.ceil(height * icon.scaleFactor)
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: true
    onStatusChanged: if (status === Image.Error) Qt.callLater(function() {
      if (art.status === Image.Error && icon.candidate + 1 < icon.sources.length) icon.candidate++
    })
  }
}
