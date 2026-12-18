import QtQuick
import QtMultimedia

Video {
    property url videoSource
    source: videoSource
    autoPlay: true
    loops: MediaPlayer.Infinite
    muted: true
    fillMode: VideoOutput.PreserveAspectCrop
}
