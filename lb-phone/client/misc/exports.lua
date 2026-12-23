local hiddenApps = {}

function GetHiddenApps()
  return hiddenApps
end

exports("ToggleHomeIndicator", function(show)
  SendNUIAction("toggleShowHomeIndicator", show)
end)

exports("ToggleLandscape", function(landscape)
  SendNUIAction("toggleLandscape", landscape)
end)

exports("OpenApp", function(appName, metadata)
  SendNUIAction("setApp", {
    name = appName,
    metadata = metadata
  })
end)

exports("CloseApp", function(options)
  options = options or {}
  debugprint("CloseApp: " .. (options.app or "nil") .. ", closeCompletely: " .. tostring(options.closeCompletely))

  SendNUIAction("closeApp", {
    app = options.app or nil,
    closeCompletely = options.closeCompletely == true
  })
end)

exports("SetAppHidden", function(appName, hidden)
  hiddenApps[appName] = hidden == true

  SendNUIAction("app:setHidden", {
    app = appName,
    hidden = hidden == true
  })
end)

exports("SetAppInstalled", function(appName, installed)
  SendNUIAction("app:setInstalled", {
    app = appName,
    installed = installed == true
  })
end)
