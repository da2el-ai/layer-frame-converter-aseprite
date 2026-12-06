-- layer-frame-converter.lua
-- レイヤーとフレームを相互に変換する
--   Layer > Frame: 表示中のフレームで選んだレイヤーを、新しいレイヤーの1フレームずつに振り分ける
--   Frame > Layer: 編集中のレイヤーで選んだフレームを、1フレームずつ新しいレイヤーに振り分ける
-- 元のレイヤーとセルは変更しない
-- 対象: Aseprite v1.3.18.6

local TITLE = "Layer Frame Converter"
local CONFIG_NAME = "layer-frame-converter.ini"

local MODE_LAYER = "Layer > Frame"
local MODE_FRAME = "Frame > Layer"
local MODE_OPTIONS = { MODE_LAYER, MODE_FRAME }
-- Layer > Frame のレイヤーの並び。Bottom > Top: 下のレイヤーから先のフレームに入れる
local SORT_LAYER_OPTIONS = { "Bottom > Top", "Top > Bottom" }
-- Frame > Layer のフレームの並び。Start > Last: 先頭のフレームを一番下のレイヤーにする
local SORT_FRAME_OPTIONS = { "Start > Last", "Last > Start" }
-- Frame > Layer で、空のフレームの扱い。Empty: 空のレイヤーを作る / Skip: 飛ばす
local EMPTY_OPTIONS = { "Empty", "Skip" }
-- Layer > Frame で、非表示レイヤーの扱い。Empty: 空のフレーム / Skip: 飛ばす / Show: 表示されているものとしてコピーする
local HIDDEN_OPTIONS = { "Empty", "Skip", "Show" }
-- Layer > Frame で、振り分けを始めるフレーム
local START_OPTIONS = { "Current Frame", "1st Frame" }

local DEFAULTS = {
  mode = MODE_LAYER,
  sortLayer = SORT_LAYER_OPTIONS[1],
  sortFrame = SORT_FRAME_OPTIONS[1],
  empty = "Empty",
  hidden = "Empty",
  layerGroup = false,
  startFrom = "Current Frame",
  layerName = "convert",
}

-- ----------------------------------------
-- 設定ファイル（前回の値）
-- ----------------------------------------

local function configPath()
  return app.fs.joinPath(app.fs.userConfigPath, CONFIG_NAME)
end

-- 値が選択肢に含まれているか
local function contains(list, value)
  for _, v in ipairs(list) do
    if v == value then return true end
  end
  return false
end

-- 前回の値を読む。読めないときや値がおかしいときは初期値を使う
local function loadConfig()
  local config = {}
  for k, v in pairs(DEFAULTS) do config[k] = v end

  local f = io.open(configPath(), "r")
  if not f then return config end
  local choices = {
    mode = MODE_OPTIONS,
    sortLayer = SORT_LAYER_OPTIONS,
    sortFrame = SORT_FRAME_OPTIONS,
    empty = EMPTY_OPTIONS,
    hidden = HIDDEN_OPTIONS,
    startFrom = START_OPTIONS,
  }
  for line in f:lines() do
    local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if key then
      if choices[key] and contains(choices[key], value) then
        config[key] = value
      elseif key == "layerGroup" then
        config.layerGroup = (value == "true")
      elseif key == "layerName" and value ~= "" then
        config.layerName = value
      end
    end
  end
  f:close()
  return config
end

-- 今回の値を保存する。失敗しても変換には影響させない
local function saveConfig(config)
  local f = io.open(configPath(), "w")
  if not f then return end
  for _, key in ipairs({ "mode", "sortLayer", "sortFrame", "empty", "hidden", "startFrom", "layerName" }) do
    f:write(key .. "=" .. config[key] .. "\n")
  end
  f:write("layerGroup=" .. tostring(config.layerGroup) .. "\n")
  f:close()
end

-- ----------------------------------------
-- レイヤーの扱い
-- ----------------------------------------

-- 注意: Aseprite の Layer は取り出すたびに別の Lua オブジェクトになるので、
-- 表のキーには使えない。同じレイヤーかどうかは == で比べる

-- layer が list に含まれているか
local function containsLayer(list, layer)
  for _, l in ipairs(list) do
    if l == layer then return true end
  end
  return false
end

-- 画像を持てるレイヤーか（グループは合成して使う。参照レイヤーは対象外）
local function isUsableLayer(layer)
  if layer.isReference then return false end
  return layer.isGroup or layer.isImage
end

-- タイムラインで選ばれているレイヤーを返す（レイヤーの範囲選択がなければ編集中のレイヤー）
local function getSelectedLayers()
  local selected = {}
  local range = app.range
  if range.type == RangeType.LAYERS or range.type == RangeType.CELS then
    for _, layer in ipairs(range.layers) do
      table.insert(selected, layer)
    end
  end
  if #selected == 0 and app.layer then
    table.insert(selected, app.layer)
  end
  return selected
end

-- タイムラインで選ばれているフレームの番号を、小さい順に返す
-- （フレームの範囲選択がなければ表示中のフレーム）
local function getSelectedFrameNumbers()
  local numbers = {}
  local range = app.range
  if range.type == RangeType.FRAMES or range.type == RangeType.CELS then
    for _, frame in ipairs(range.frames) do
      table.insert(numbers, frame.frameNumber)
    end
  end
  if #numbers == 0 then
    table.insert(numbers, app.frame and app.frame.frameNumber or 1)
  end
  table.sort(numbers)
  return numbers
end

-- 選ばれたレイヤーを、下のレイヤーから順に返す
-- 戻り値の各要素は { layer = レイヤー, hidden = レイヤー自身か親のグループが非表示か }
-- 親のグループも選ばれているレイヤーは除く（グループの合成に含まれるため）
local function sortLayersBottomToTop(sprite, selected)
  local result = {}
  -- sprite.layers は下のレイヤーから並んでいる
  local function walk(layers, parentHidden)
    for _, layer in ipairs(layers) do
      local hidden = parentHidden or not layer.isVisible
      if containsLayer(selected, layer) then
        if isUsableLayer(layer) then
          table.insert(result, { layer = layer, hidden = hidden })
        end
      elseif layer.isGroup then
        walk(layer.layers, hidden)
      end
    end
  end
  walk(sprite.layers, false)
  return result
end

-- ----------------------------------------
-- 画像の取り出し
-- ----------------------------------------

-- タイルマップのセルを、タイルを並べた画像にする（タイルの反転フラグは扱わない）
local function renderTilemap(cel, layer, sprite)
  local tileset = layer.tileset
  local tileSize = tileset.grid.tileSize
  local map = cel.image
  local result = Image(map.width * tileSize.width, map.height * tileSize.height, sprite.colorMode)
  for it in map:pixels() do
    local index = app.pixelColor.tileI(it())
    if index > 0 then
      local tile = tileset:getTile(index)
      if tile then
        result:drawImage(tile, Point(it.x * tileSize.width, it.y * tileSize.height))
      end
    end
  end
  return result
end

-- セルの画像を返す（タイルマップならタイルを並べた画像にする）
local function celImage(cel, layer, sprite)
  if layer.isTilemap then
    return renderTilemap(cel, layer, sprite)
  end
  return cel.image
end

-- グループの中のレイヤーを、表示されている見た目どおりに target（キャンバスと同じ大きさ）へ重ねる
-- グループの中の非表示レイヤーは描かない。RGB のスプライトでだけ使う
local function compositeChildren(group, frameNumber, target, sprite)
  for _, child in ipairs(group.layers) do
    if child.isVisible and not child.isReference then
      if child.isGroup then
        local buffer = Image(sprite.width, sprite.height, ColorMode.RGB)
        compositeChildren(child, frameNumber, buffer, sprite)
        target:drawImage(buffer, Point(0, 0), child.opacity, child.blendMode)
      elseif child.isImage then
        local cel = child:cel(frameNumber)
        if cel then
          -- 背景レイヤーは不透明度を持たないので、常に 255 として扱う
          local layerOpacity = child.isBackground and 255 or child.opacity
          local opacity = math.floor(cel.opacity * layerOpacity / 255 + 0.5)
          target:drawImage(celImage(cel, child, sprite), cel.position, opacity, child.blendMode)
        end
      end
    end
  end
end

-- 画像の透明でない部分だけを切り出す。すべて透明なら nil を返す
local function trimImage(image, position)
  if image:isEmpty() then return nil end
  local bounds = image:shrinkBounds()
  if bounds.isEmpty then return nil end
  if bounds.x == 0 and bounds.y == 0 and bounds.width == image.width and bounds.height == image.height then
    return image, position
  end
  local trimmed = Image(bounds.width, bounds.height, image.colorMode)
  trimmed:drawImage(image, Point(-bounds.x, -bounds.y))
  return trimmed, Point(position.x + bounds.x, position.y + bounds.y)
end

-- レイヤーの、指定したフレームの中身を返す
-- 戻り値: image, position, opacity（空なら nil）
-- グループは中のレイヤーを合成する（グループ自身の不透明度と合成モードは反映しない）
local function getContent(layer, frameNumber, sprite)
  if layer.isGroup then
    local buffer = Image(sprite.width, sprite.height, ColorMode.RGB)
    compositeChildren(layer, frameNumber, buffer, sprite)
    local image, position = trimImage(buffer, Point(0, 0))
    if not image then return nil end
    return image, position, 255
  end

  local cel = layer:cel(frameNumber)
  if not cel then return nil end
  local image = celImage(cel, layer, sprite)
  if image:isEmpty() then return nil end
  return image, cel.position, cel.opacity
end

-- ----------------------------------------
-- 新しいレイヤーの作成
-- ----------------------------------------

-- 新しいレイヤー（グループ）を、parent の中の stackIndex の位置に置く
local function placeLayer(layer, parent, stackIndex)
  layer.parent = parent
  layer.stackIndex = stackIndex
end

-- 新しい通常のレイヤーを作る（合成モードは Normal）
local function createLayer(sprite, name)
  local layer = sprite:newLayer()
  layer.name = name
  layer.blendMode = BlendMode.NORMAL
  layer.opacity = 255
  return layer
end

-- フレームが frameNumber 枚になるまで、最後のフレームの後ろに空のフレームを足す
-- 足したフレームの長さは、もとの最後のフレームと同じにする
local function ensureFrames(sprite, frameNumber)
  local duration = sprite.frames[#sprite.frames].duration
  while #sprite.frames < frameNumber do
    local frame = sprite:newEmptyFrame(#sprite.frames + 1)
    frame.duration = duration
  end
end

-- ----------------------------------------
-- 変換
-- ----------------------------------------

-- sortLayersBottomToTop の結果にグループがあるか
local function hasGroup(entries)
  for _, entry in ipairs(entries) do
    if entry.layer.isGroup then return true end
  end
  return false
end

local GROUP_COLOR_MODE_MESSAGE = "グループの合成は RGB のスプライトでだけ使えます"

-- Layer > Frame
-- 表示中のフレームで選んだレイヤーを、新しいレイヤーの1フレームずつに振り分ける
local function layerToFrame(sprite, data)
  local layers = sortLayersBottomToTop(sprite, getSelectedLayers())
  if #layers == 0 then
    app.alert("変換できるレイヤーが選ばれていません")
    return
  end
  if hasGroup(layers) and sprite.colorMode ~= ColorMode.RGB then
    app.alert(GROUP_COLOR_MODE_MESSAGE)
    return
  end

  -- 新しいレイヤーは、選んだレイヤーのうち一番上のものの上に置く
  local topLayer = layers[#layers].layer
  local parent = topLayer.parent
  local insertIndex = topLayer.stackIndex + 1

  if data.sortLayer == "Top > Bottom" then
    local reversed = {}
    for i = #layers, 1, -1 do table.insert(reversed, layers[i]) end
    layers = reversed
  end

  local sourceFrame = app.frame and app.frame.frameNumber or 1
  local startFrame = (data.startFrom == "1st Frame") and 1 or sourceFrame

  -- 振り分ける中身を先に集める（Skip のレイヤーは入れない。Empty のレイヤーは空として入れる）
  local contents = {}
  for _, entry in ipairs(layers) do
    if entry.hidden and data.hidden == "Skip" then
      -- 飛ばす
    elseif entry.hidden and data.hidden == "Empty" then
      table.insert(contents, false)
    else
      local image, position, opacity = getContent(entry.layer, sourceFrame, sprite)
      if image then
        table.insert(contents, { image = image, position = position, opacity = opacity })
      else
        table.insert(contents, false)
      end
    end
  end
  if #contents == 0 then
    app.alert("振り分けるレイヤーがありません（すべて非表示で Skip になりました）")
    return
  end

  app.transaction(TITLE, function()
    ensureFrames(sprite, startFrame + #contents - 1)
    local newLayer = createLayer(sprite, data.layerName)
    placeLayer(newLayer, parent, insertIndex)
    for i, content in ipairs(contents) do
      if content then
        local cel = sprite:newCel(newLayer, startFrame + i - 1, content.image, content.position)
        cel.opacity = content.opacity
      end
    end
    app.layer = newLayer
    app.frame = sprite.frames[startFrame]
  end)
end

-- Frame > Layer
-- 編集中のレイヤーで選んだフレームを、1フレームずつ新しいレイヤーに振り分ける
-- 新しいレイヤーの絵は、すべて表示中のフレームに置く
local function frameToLayer(sprite, data)
  local source = app.layer
  if not source or not isUsableLayer(source) then
    app.alert("変換できるレイヤーを選んでください")
    return
  end
  if source.isGroup and sprite.colorMode ~= ColorMode.RGB then
    app.alert(GROUP_COLOR_MODE_MESSAGE)
    return
  end

  local frameNumbers = getSelectedFrameNumbers()
  if data.sortFrame == "Last > Start" then
    local reversed = {}
    for i = #frameNumbers, 1, -1 do table.insert(reversed, frameNumbers[i]) end
    frameNumbers = reversed
  end
  local destFrame = app.frame and app.frame.frameNumber or 1

  -- 下に置くレイヤーから順に中身を集める（Skip の空フレームは入れない）
  local contents = {}
  for _, frameNumber in ipairs(frameNumbers) do
    local image, position, opacity = getContent(source, frameNumber, sprite)
    if image then
      table.insert(contents, { frameNumber = frameNumber, image = image, position = position, opacity = opacity })
    elseif data.empty == "Empty" then
      table.insert(contents, { frameNumber = frameNumber })
    end
  end
  if #contents == 0 then
    app.alert("振り分けるフレームがありません（すべて空で Skip になりました）")
    return
  end

  app.transaction(TITLE, function()
    -- 新しいレイヤーは、編集中のレイヤーの上に置く
    local parent = source.parent
    local insertIndex = source.stackIndex + 1
    if data.layerGroup then
      local group = sprite:newGroup()
      group.name = data.layerName
      placeLayer(group, parent, insertIndex)
      parent = group
      insertIndex = 1
    end

    local lastLayer
    for _, content in ipairs(contents) do
      local newLayer = createLayer(sprite, data.layerName .. "_" .. content.frameNumber)
      placeLayer(newLayer, parent, insertIndex)
      insertIndex = insertIndex + 1
      if content.image then
        local cel = sprite:newCel(newLayer, destFrame, content.image, content.position)
        cel.opacity = content.opacity
      end
      lastLayer = newLayer
    end
    app.layer = lastLayer
    app.frame = sprite.frames[destFrame]
  end)
end

-- ----------------------------------------
-- ダイアログ
-- ----------------------------------------

-- モードに合わせて、使う設定だけを使える状態にする
local function updateDialog(dlg, sortValues)
  local isLayer = (dlg.data.mode == MODE_LAYER)
  dlg:modify {
    id = "sort",
    options = isLayer and SORT_LAYER_OPTIONS or SORT_FRAME_OPTIONS,
    option = isLayer and sortValues.layer or sortValues.frame,
  }
  dlg:modify { id = "hidden", enabled = isLayer }
  dlg:modify { id = "startFrom", enabled = isLayer }
  dlg:modify { id = "empty", enabled = not isLayer }
  dlg:modify { id = "layerGroup", enabled = not isLayer }
end

local function main()
  local sprite = app.sprite
  if not sprite then
    app.alert("スプライトを開いてください")
    return
  end

  local config = loadConfig()
  -- Sort はモードごとに選択肢が違うので、それぞれの値を覚えておく
  local sortValues = { layer = config.sortLayer, frame = config.sortFrame }
  local isLayer = (config.mode == MODE_LAYER)

  local dlg = Dialog { title = TITLE }
  dlg:combobox {
    id = "mode",
    label = "Mode",
    option = config.mode,
    options = MODE_OPTIONS,
    onchange = function() updateDialog(dlg, sortValues) end,
  }
  dlg:combobox {
    id = "sort",
    label = "Sort",
    option = isLayer and sortValues.layer or sortValues.frame,
    options = isLayer and SORT_LAYER_OPTIONS or SORT_FRAME_OPTIONS,
    onchange = function()
      if dlg.data.mode == MODE_LAYER then
        sortValues.layer = dlg.data.sort
      else
        sortValues.frame = dlg.data.sort
      end
    end,
  }
  dlg:combobox {
    id = "hidden",
    label = "Hidden",
    option = config.hidden,
    options = HIDDEN_OPTIONS,
    enabled = isLayer,
  }
  dlg:combobox {
    id = "startFrom",
    label = "Start From",
    option = config.startFrom,
    options = START_OPTIONS,
    enabled = isLayer,
  }
  dlg:combobox {
    id = "empty",
    label = "Empty",
    option = config.empty,
    options = EMPTY_OPTIONS,
    enabled = not isLayer,
  }
  dlg:check {
    id = "layerGroup",
    label = "Layer Group",
    selected = config.layerGroup,
    enabled = not isLayer,
  }
  dlg:entry {
    id = "layerName",
    label = "Layer Name",
    text = config.layerName,
  }
  dlg:button { id = "ok", text = "OK", focus = true }
  dlg:button { id = "cancel", text = "Cancel" }
  dlg:show()

  local d = dlg.data
  if not d.ok then return end

  -- Sort は今のモードの値を最後に読み直す
  if d.mode == MODE_LAYER then
    sortValues.layer = d.sort
  else
    sortValues.frame = d.sort
  end

  local layerName = d.layerName:match("^%s*(.-)%s*$")
  if layerName == "" then layerName = DEFAULTS.layerName end

  local data = {
    mode = d.mode,
    sortLayer = sortValues.layer,
    sortFrame = sortValues.frame,
    empty = d.empty,
    hidden = d.hidden,
    layerGroup = d.layerGroup,
    startFrom = d.startFrom,
    layerName = layerName,
  }
  saveConfig(data)

  if data.mode == MODE_LAYER then
    layerToFrame(sprite, data)
  else
    frameToLayer(sprite, data)
  end
  app.refresh()
end

main()
