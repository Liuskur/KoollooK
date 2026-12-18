var plasma = getApiVersion(1);

var layout = {
    "desktops": [
        {
            "applets": [],
            "config": {
                "/": {
                    "formfactor": "0",
                    "immutability": "1",
                    "lastScreen": "0",
                    "wallpaperplugin": "org.kde.image"
                }
            },
            "wallpaperPlugin": "org.kde.image"
        }
    ],
    "panels": [
        {
            "alignment": "center",
            "applets": [
                { "plugin": "org.kde.plasma.kickoff" },
                { "plugin": "org.kde.plasma.icontasks" },
                { "plugin": "org.kde.plasma.systemtray" },
                { "plugin": "org.kde.plasma.weather" },
                { "plugin": "org.kde.plasma.digitalclock" },
                { "plugin": "org.kde.plasma.minimizeall" }
            ],
            "config": {
                "/": {
                    "formfactor": "2",
                    "immutability": "1",
                    "lastScreen": "0",
                    "wallpaperplugin": "org.kde.image"
                }
            },
            "height": 2.8,
            "hiding": "normal",
            "lengthMode": "fill",
            "location": "bottom",
            "opacity": "translucent"
        }
    ],
    "serializationFormatVersion": "1"
};

plasma.loadSerializedLayout(layout);
