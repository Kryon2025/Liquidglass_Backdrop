import QtQuick
import QtQuick.Layouts
import RinUI
import ClassWidgets.Components
import Qt.labs.settings as QtSettings

// Liquid Glass · search bar moved into the Search page (no longer in Plaza title bar).
// @liquidglass-host-patch 0.1.0
FluentPage {
    id: root
    title: root.hasQuery ? "\u201C" + root.query + "\u201D" : qsTr("Search")
    horizontalPadding: 0
    wrapperWidth: width - 42 * 2

    // 由导航 push 传入的搜索关键词
    property string query: ""
    // 页内搜索框当前输入（提交后才更新 query）
    readonly property string baseUrl: PlazaBridge.baseUrl
    property var plugins: []
    property var tags: []
    property var suggestions: []
    property var recommendedPlugins: []
    property string activeTag: ""
    property string sort: "relevance"
    property int page: 1
    property int perPage: 12
    property int total: 0
    property int totalPages: 1
    property bool loading: false
    property bool suggestionsLoading: false
    property bool recommendedPluginsLoading: false
    property string errorMessage: ""
    property int searchSerial: 0
    property int suggestionsSerial: 0
    property int recommendationsSerial: 0
    property var activeSearchRequest: null
    property var activeTagsRequest: null
    property var activeSuggestionsRequest: null
    property var activeRecommendationsRequest: null
    property var flickable: null
    readonly property int prefetchThreshold: 50

    readonly property bool hasQuery: query.trim().length > 0
    readonly property bool hasMore: hasQuery && !loading && page < totalPages && errorMessage.length === 0

    // Liquid Glass：搜索页内的 AutoSuggestBox 状态
    property var searchSuggestions: []
    property var chosenSuggestion: null
    property int requestSerial: 0
    property var activeSuggestionRequest: null
    property bool updatingSuggestions: false

    onQueryChanged: {
        console.log("[Search] onQueryChanged fired, query:", query, "hasQuery:", hasQuery)
        activeTag = ""
        // 注意：不能依赖 hasQuery，QML readonly binding 在信号处理期间尚未重新计算
        if (query.trim().length > 0)
            search(1)
        else {
            loadSuggestions()
            loadRecommendedPlugins()
        }
    }

    function request(url, callback, failure) {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (xhr.status >= 200 && xhr.status < 300) {
                try { callback(JSON.parse(xhr.responseText)) }
                catch (error) { failure(qsTr("Invalid server response.")) }
            } else {
                failure(xhr.status + " " + xhr.statusText)
            }
        }
        xhr.open("GET", url)
        xhr.send()
        return xhr
    }

    function findFlickable() {
        var p = layout.parent
        while (p) {
            if (p.toString().indexOf("Flickable") !== -1) {
                flickable = p
                return
            }
            p = p.parent
        }
    }

    function search(nextPage, append) {
        var serial = ++searchSerial
        console.log("[Search] search called, nextPage:", nextPage, "append:", append, "hasQuery:", hasQuery, "query:", query)
        if (activeSearchRequest)
            activeSearchRequest.abort()
        // 注意：不能依赖 hasQuery，从 onQueryChanged 调用时 binding 尚未更新
        if (query.trim().length === 0) {
            plugins = []
            total = 0
            totalPages = 1
            return
        }
        var targetPage = nextPage || 1
        var isAppend = append === true && targetPage > 1
        if (!isAppend)
            plugins = []
        page = targetPage
        loading = true
        errorMessage = ""
        var params = "?q=" + encodeURIComponent(query.trim())
            + "&page=" + page + "&per_page=" + perPage
            + "&sort=" + encodeURIComponent(sort)
        if (activeTag) params += "&tag=" + encodeURIComponent(activeTag)
        var requestUrl = baseUrl + "/api/plugins/search" + params
        activeSearchRequest = request(requestUrl, function(response) {
            if (serial !== searchSerial) {
                console.log("[Search] serial mismatch, ignoring response")
                return
            }
            if (response.ok === false) {
                if (!isAppend) plugins = []
                total = 0
                totalPages = 1
                errorMessage = response.error || qsTr("The plaza rejected the request.")
            } else {
                var newItems = response.data instanceof Array ? response.data : []
                plugins = isAppend ? plugins.concat(newItems) : newItems
                total = response.meta && response.meta.total !== undefined ? response.meta.total : plugins.length
                totalPages = response.meta && response.meta.total_pages ? response.meta.total_pages : 1
            }
            loading = false
        }, function(error) {
            console.log("[Search] search request failed:", error)
            if (serial !== searchSerial)
                return
            if (!isAppend) plugins = []
            total = 0
            totalPages = 1
            errorMessage = qsTr("Unable to search plugins: ") + error
            loading = false
        })
    }

    function loadMore() {
        if (!hasMore)
            return
        search(page + 1, true)
    }

    function checkLoadMore() {
        if (!flickable || !hasMore)
            return
        var remaining = flickable.contentHeight - (flickable.contentY + flickable.height)
        if (remaining <= prefetchThreshold)
            loadMore()
    }

    function loadTags() {
        if (activeTagsRequest)
            activeTagsRequest.abort()
        activeTagsRequest = request(baseUrl + "/api/plugins/tags", function(response) {
            tags = response.data instanceof Array ? response.data : []
        }, function() { tags = [] })
    }

    function loadSuggestions() {
        var serial = ++suggestionsSerial
        if (activeSuggestionsRequest)
            activeSuggestionsRequest.abort()
        suggestions = []
        suggestionsLoading = true
        activeSuggestionsRequest = request(baseUrl + "/api/plugins/suggest?limit=12", function(response) {
            if (serial !== suggestionsSerial)
                return
            suggestions = response.ok !== false && response.data instanceof Array ? response.data : []
            suggestionsLoading = false
        }, function() {
            if (serial !== suggestionsSerial)
                return
            suggestions = []
            suggestionsLoading = false
        })
    }

    function loadRecommendedPlugins() {
        var serial = ++recommendationsSerial
        if (activeRecommendationsRequest)
            activeRecommendationsRequest.abort()
        recommendedPlugins = []
        recommendedPluginsLoading = true
        activeRecommendationsRequest = request(baseUrl + "/api/plugins/random?limit=6", function(response) {
            if (serial !== recommendationsSerial)
                return
            recommendedPlugins = response.ok !== false && response.data instanceof Array ? response.data : []
            recommendedPluginsLoading = false
        }, function() {
            if (serial !== recommendationsSerial)
                return
            recommendedPlugins = []
            recommendedPluginsLoading = false
        })
    }

    function chooseSuggestion(item) {
        if (!item)
            return
        if (item.type === "plugin" && item.pluginId) {
            navigationView.push(PathManager.qml("pages/plaza/Plugin.qml"), { pluginId: item.pluginId })
        } else if (item.value) {
            if (searchField.text !== item.value)
                searchField.text = item.value
            query = item.value
        }
    }

    function selectTag(tagId) {
        activeTag = tagId
        search(1, false)
    }

    function selectSort(value) {
        sort = value
        search(1, false)
    }

    Component.onCompleted: {
        findFlickable()
        if (searchField.text !== root.query)
            searchField.text = root.query
        loadTags()
        if (hasQuery)
            search(1)
        else {
            loadSuggestions()
            loadRecommendedPlugins()
        }
    }

    Component.onDestruction: {
        ++searchSerial
        ++suggestionsSerial
        ++recommendationsSerial
        if (activeSearchRequest)
            activeSearchRequest.abort()
        if (activeSuggestionsRequest)
            activeSuggestionsRequest.abort()
        if (activeRecommendationsRequest)
            activeRecommendationsRequest.abort()
        if (activeTagsRequest)
            activeTagsRequest.abort()
        ++requestSerial
        if (activeSuggestionRequest)
            activeSuggestionRequest.abort()
        activeSuggestionRequest = null
    }

    Connections {
        target: root.flickable
        enabled: root.flickable !== null
        function onContentYChanged() { root.checkLoadMore() }
        function onContentHeightChanged() { root.checkLoadMore() }
    }

    // 液态玻璃：搜索页自己的长条搜索框固定在页头，滚动搜索结果时常驻可见。
    header: Item {
        height: 152
        QtSettings.Settings {
            id: liquidGlassSearchMode
            category: "LiquidGlassUi"
            property string specialMode: "default"
        }
        ColumnLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(root.width - root.horizontalPadding * 2, root.wrapperWidth)
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.title
                typography: Typography.Title
                horizontalAlignment: Text.AlignLeft
            }

            // 液态玻璃：与页标题「搜索」左对齐的大号圆润长条搜索框；点击/聚焦有弹性放大和描边反馈
            AutoSuggestBox {
                id: searchField
                readonly property bool darkMode: Theme.currentTheme ? Theme.currentTheme.isDark : false
                readonly property bool glassLightMode: !darkMode && liquidGlassSearchMode.specialMode === "glass_light"
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                implicitHeight: 56
                leftPadding: 52
                rightPadding: 22
                topPadding: 0
                bottomPadding: 0
                verticalAlignment: Text.AlignVCenter
                placeholderText: qsTr("Search plugins...")
                placeholderTextColor: darkMode ? Qt.rgba(1, 1, 1, 0.50) : Qt.rgba(0.12, 0.28, 0.38, 0.52)
                color: darkMode ? "#FFFFFF" : "#133246"
                selectionColor: Theme.currentTheme.colors.primaryColor
                selectedTextColor: darkMode ? "#111111" : "#FFFFFF"
                font.pixelSize: 16
                selectByMouse: true
                suggestions: root.searchSuggestions
                textRole: "label"
                scale: activeFocus ? 1.012 : (searchHover.hovered ? 1.006 : 1.0)
                Behavior on scale {
                    NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
                }
                HoverHandler { id: searchHover }

                background: Rectangle {
                    radius: height / 2
                    color: searchField.activeFocus
                        ? (searchField.darkMode ? Qt.rgba(1, 1, 1, 0.115) : Qt.rgba(1, 1, 1, 1.0))
                        : (searchField.darkMode ? Qt.rgba(1, 1, 1, 0.075) : (searchField.glassLightMode ? Qt.rgba(1, 1, 1, 0.76) : Qt.rgba(0.965, 0.972, 0.98, 0.98)))
                    border.width: searchField.activeFocus ? 1.6 : 1
                    border.color: searchField.activeFocus
                        ? Theme.currentTheme.colors.primaryColor
                        : (searchField.darkMode ? Qt.rgba(1, 1, 1, 0.13) : (searchField.glassLightMode ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(0.18, 0.24, 0.28, 0.16)))
                    Behavior on color { ColorAnimation { duration: 170 } }
                    Behavior on border.color { ColorAnimation { duration: 170 } }
                    Behavior on border.width { NumberAnimation { duration: 170 } }
                }
                Icon {
                    anchors.left: parent.left
                    anchors.leftMargin: 19
                    anchors.verticalCenter: parent.verticalCenter
                    name: "ic_fluent_search_20_regular"
                    size: 20
                    color: searchField.activeFocus ? Theme.currentTheme.colors.primaryColor : (searchField.darkMode ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(0.12, 0.28, 0.38, 0.62))
                    Behavior on color { ColorAnimation { duration: 170 } }
                }

                Timer {
                    id: inlineSuggestDebounce
                    interval: 250
                    repeat: false
                    onTriggered: searchField.refreshSuggestions()
                }

                function refreshSuggestions() {
                    var keyword = text.trim()
                    if (!keyword) {
                        root.searchSuggestions = []
                        return
                    }
                    var serial = ++root.requestSerial
                    if (root.activeSuggestionRequest)
                        root.activeSuggestionRequest.abort()
                    var xhr = new XMLHttpRequest()
                    root.activeSuggestionRequest = xhr
                    xhr.onreadystatechange = function() {
                        if (xhr.readyState !== XMLHttpRequest.DONE || serial !== root.requestSerial)
                            return
                        root.activeSuggestionRequest = null
                        if (xhr.status < 200 || xhr.status >= 300) {
                            root.searchSuggestions = []
                            return
                        }
                        try {
                            var response = JSON.parse(xhr.responseText)
                            var items = response.ok !== false && response.data instanceof Array ? response.data : []
                            if (text.trim() !== keyword)
                                return
                            root.searchSuggestions = items
                            // AutoSuggestBox filters when its text changes; refresh its built-in model after async response.
                            root.updatingSuggestions = true
                            userInput = false
                            text = ""
                            userInput = true
                            text = keyword
                            root.updatingSuggestions = false
                        } catch (error) {
                            root.searchSuggestions = []
                        }
                    }
                    xhr.open("GET", PlazaBridge.baseUrl + "/api/plugins/suggest?q="
                             + encodeURIComponent(keyword) + "&limit=8")
                    xhr.send()
                }

                function submitInlineSearch(keyword) {
                    var q = keyword.trim()
                    if (!q)
                        return
                    if (root.query === q)
                        root.search(1, false)
                    else
                        root.query = q
                }

                onTextChanged: {
                    if (root.updatingSuggestions)
                        return
                    root.chosenSuggestion = null
                    if (text.trim()) {
                        inlineSuggestDebounce.restart()
                    } else {
                        inlineSuggestDebounce.stop()
                        ++root.requestSerial
                        if (root.activeSuggestionRequest)
                            root.activeSuggestionRequest.abort()
                        root.activeSuggestionRequest = null
                        root.searchSuggestions = []
                        if (root.hasQuery)
                            root.query = ""
                    }
                }

                onSuggestionChosen: function(label) {
                    for (var i = 0; i < root.searchSuggestions.length; ++i) {
                        if (root.searchSuggestions[i] && root.searchSuggestions[i].label === label) {
                            root.chosenSuggestion = root.searchSuggestions[i]
                            return
                        }
                    }
                }

                onAccepted: {
                    var keyword = text.trim()
                    if (!keyword)
                        return
                    if (root.chosenSuggestion && root.chosenSuggestion.type === "plugin" && root.chosenSuggestion.pluginId) {
                        navigationView.push(PathManager.qml("pages/plaza/Plugin.qml"), { pluginId: root.chosenSuggestion.pluginId })
                    } else {
                        submitInlineSearch(root.chosenSuggestion && root.chosenSuggestion.value ? root.chosenSuggestion.value : keyword)
                    }
                    root.chosenSuggestion = null
                }
            }


        }
    }

    ColumnLayout {
        id: layout
        Layout.fillWidth: true
        spacing: 16

        Grid {
            Layout.fillWidth: true
            columns: Math.floor(width / (300 + 6))
            rowSpacing: 12
            columnSpacing: 12
            layoutDirection: GridLayout.LeftToRight
            visible: !root.hasQuery && !root.suggestionsLoading && root.suggestions.length > 0

            Repeater {
                model: root.suggestions

                delegate: Button {
                    width: 300
                    required property var modelData
                    flat: true
                    highlighted: true
                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 12
                        spacing: 6

                        Icon {
                            name: "ic_fluent_search_20_regular"
                            color: Colors.proxy.primaryColor
                            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                        }

                        Text {
                            text: modelData.label || modelData.value || ""
                            color: Colors.proxy.primaryColor
                            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                        }

                        Item { Layout.fillWidth: true }
                    }
                    // icon.name: "ic_fluent_search_20_regular"
                    // text: modelData.label || modelData.value || ""
                    onClicked: root.chooseSuggestion(modelData)
                }
            }
        }

        PlazaLoading {
            Layout.fillWidth: true
            visible: !root.hasQuery && (root.suggestionsLoading || root.recommendedPluginsLoading)
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 12
            visible: !root.hasQuery && !root.recommendedPluginsLoading && root.recommendedPlugins.length > 0
            text: qsTr("Suggested plugins")
            typography: Typography.BodyLarge
        }

        PluginGrid {
            Layout.fillWidth: true
            visible: !root.hasQuery && !root.recommendedPluginsLoading && root.recommendedPlugins.length > 0
            plugins: root.recommendedPlugins
            loading: false
        }

        // 头部：标题（左）+ 排序（右），下方标签筛选
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12
            visible: root.hasQuery

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Segmented {
                    enabled: !root.loading

                    SegmentedItem {
                        text: qsTr("All")
                        checked: root.activeTag === ""
                        onClicked: root.selectTag("")
                    }

                    Repeater {
                        model: root.tags instanceof Array ? root.tags.slice(0, 5) : []

                        delegate: SegmentedItem {
                            required property var modelData
                            readonly property string tagId: modelData.id || modelData.name || ""
                            text: modelData.name || modelData.id || ""
                            checked: root.activeTag === tagId
                            onClicked: root.selectTag(tagId)
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                DropDownButton {
                    Layout.alignment: Qt.AlignRight
                    enabled: !root.loading
                    text: root.sort === "relevance" ? qsTr("Relevance")
                        : root.sort === "name" ? qsTr("Name")
                        : root.sort === "rating" ? qsTr("Rating")
                        : root.sort === "downloads" ? qsTr("Downloads")
                        : qsTr("Latest")
                    icon.name: "ic_fluent_arrow_sort_20_regular"

                    MenuItem { text: qsTr("Relevance"); onTriggered: root.selectSort("relevance") }
                    MenuItem { text: qsTr("Latest"); onTriggered: root.selectSort("latest") }
                    MenuItem { text: qsTr("Name"); onTriggered: root.selectSort("name") }
                    MenuItem { text: qsTr("Rating"); onTriggered: root.selectSort("rating") }
                    MenuItem { text: qsTr("Downloads"); onTriggered: root.selectSort("downloads") }
                }
            }
        }

        PlazaLoading {
            Layout.fillWidth: true
            visible: root.hasQuery && root.loading && root.page === 1
        }

        PluginGrid {
            Layout.fillWidth: true
            visible: root.hasQuery && root.errorMessage.length === 0 && root.plugins.length > 0
            plugins: root.plugins
            loading: false
        }

        PlazaLoading {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 8
            visible: root.hasQuery && root.loading && root.page > 1
        }

        ErrorState {
            Layout.fillWidth: true
            visible: root.hasQuery && !root.loading && root.errorMessage.length > 0
            title: qsTr("Could not search plugins")
            description: root.errorMessage
            onRetryRequested: root.search(root.page, root.page > 1)
        }

        EmptyState {
            Layout.fillWidth: true
            visible: !root.hasQuery
                && !root.suggestionsLoading
                && !root.recommendedPluginsLoading
                && root.suggestions.length === 0
                && root.recommendedPlugins.length === 0
            // iconName: "ic_fluent_search_24_regular"
            title: qsTr("Search the plaza")
            description: qsTr("No suggested keywords are available.")
        }

        EmptyState {
            Layout.fillWidth: true
            visible: root.hasQuery && !root.loading && root.errorMessage.length === 0 && root.plugins.length === 0
            // iconName: "ic_fluent_search_info_24_regular"
            title: qsTr("No plugins found")
            description: qsTr("Try another search or category.")
        }
    }
}
