--[[ vim config just for this file

set makeprg=./build_and_run.sh
nnoremap <cr> :make<cr>

--]]

import "CoreLibs/graphics"
import "CoreLibs/object"
import "CoreLibs/sprites"

local gfx <const> = playdate.graphics
local kData = nil
local kWidth = nil
local kHeight = nil
local kTex = nil
local kAcc = nil

function connectionClosed2()
  print('connectionClosed2')
end

function requestComplete2()
  print('requestComplete2')
end

function requestCallback2(conn)
  print('requestCallback2')
end

function headersRead2()
  print('headersRead2')
end

function connectionClosed()
  print('connectionClosed')
end

function requestComplete()
  print('requestComplete')
  kAcc = 0
end

function requestCallback(conn)
  print('requestCallback')
  -- check the number of bytes available to read
  local bytes = conn:getBytesAvailable()
  print(string.format("HTTP GET getBytesAvailable: %i", bytes))

  -- read that number of bytes
  local res = conn:read(bytes)
  -- print(string.format("\tHTTP data received: %s", res))
  print(res:sub(1, 12))
  print()
  lines = {}
  for s in res:gmatch('[^\r\n]+') do
    table.insert(lines, s)
  end
  assert(lines[1] == 'P4')
  dims = {}
  for s in lines[2]:gmatch('[^ ]+') do
    table.insert(dims, s)
  end
  kWidth = tonumber(dims[1])
  kHeight = tonumber(dims[2])
  kData = res:sub(lines[1]:len() + lines[2]:len() + 3)
  -- TODO send the image to the printer
end

function drawToTex()
  gfx.pushContext(kTex)
  if true then
    local widthInBytes = (kWidth + 7) // 8
    print(widthInBytes)
    for i = 1, kData:len() do
      local y = (i - 1) // widthInBytes
      local xBase = ((i - 1) % widthInBytes) * 8
      local byte = kData:byte(i, i)
      for j = 1, 8 do
        if byte & 0x01 == 0x01 then
          gfx.setColor(gfx.kColorBlack)
        else
          gfx.setColor(gfx.kColorWhite)
        end
        gfx.drawPixel(xBase + 8 - j, y)
        byte = byte >> 1
      end
    end
  end
  gfx.popContext()
end

function headersRead()
  print('headersRead')
end

function fetchImg()
  print("connecting...")
  local conn = playdate.network.http.new("localhost", 3000, false, ":3")
  assert(conn)

  conn:setHeadersReadCallback(headersRead)
  conn:setConnectionClosedCallback(connectionClosed)
  conn:setRequestCompleteCallback(requestComplete)
  conn:setRequestCallback(requestCallback)

  conn:setConnectTimeout(2)
  conn:setKeepAlive(true)

  -- Send a GET request
  local get_request, get_error = conn:get("/?url=https://cataas.com/cat?width=400&size=small")
  assert(get_request, get_error)
end

function dumpTable(t)
  for k, v in pairs(t) do
    print(k.."=", v)
  end
end

function onConnect(err)
  if err then
    print(err)
    return
  end
  print("Playdate is online!")
  coroutine.resume(coroutine.create(fetchImg))
end


function init()
  playdate.network.setEnabled(true, onConnect)
  kAcc = 0
end

function clearTex()
  gfx.pushContext(kTex)
    gfx.setBackgroundColor(gfx.kColorWhite)
    gfx.clear()
  gfx.popContext()
end

function initTex(width, height)
  kTex = gfx.image.new(width, height)
  gfx.pushContext(kTex)
    gfx.setBackgroundColor(gfx.kColorWhite)
    gfx.clear()
    gfx.setColor(gfx.kColorBlack)
    gfx.drawRect(0, 0, width, height)
    gfx.drawPixel(100, 100)
  gfx.popContext()
end

function u16le(n)
  return string.char(n & 0x00ff) .. string.char((n >> 8) & 0x00ff)
end

function sendToPrinter()
  local escpos = '\x1d\x28\x4c'
  escpos = escpos .. u16le(kData:len() + 10)
  escpos = escpos .. '\x30\x70\x30\x01\x01\x31'
  escpos = escpos .. u16le(kWidth)
  escpos = escpos .. u16le(kHeight)
  escpos = escpos .. kData
  escpos = escpos .. '\x1d\x28\x4c\x02\x00\x30\x32\x00'
  escpos = escpos .. '\x1b\x64\x06'
  escpos = escpos .. '\x1d\x56\x00'

  playdate.setNewlinePrinted(false)
  for i = 1, escpos:len() do
    print(string.format('%02x ', escpos:byte(i, i)))
    if (i - 1) % 16 == 0 then
      print('\n')
    end
  end
  playdate.setNewlinePrinted(true)
  postBytesToPrinter(escpos)
end

function postBytesToPrinter(data)
  local conn = playdate.network.http.new("10.100.1.159", 4000, false, ":3 :3")
  assert(conn)

  conn:setHeadersReadCallback(headersRead2)
  conn:setConnectionClosedCallback(connectionClosed2)
  conn:setRequestCompleteCallback(requestComplete2)
  conn:setRequestCallback(requestCallback2)

  conn:setConnectTimeout(2)
  conn:setKeepAlive(true)

  local post_request, post_error = conn:post('/escpos', 'Content-Type: application/octet-stream', data)
  print(post_request)
  print(post_error)
end

function playdate.update()
  local deltaTime = playdate.getElapsedTime()
  playdate.resetElapsedTime()

  local change, _ = playdate.getCrankChange()
  if change > 0 then
    kAcc += change
  end

  if kHeight and kAcc and kAcc > kHeight then
    sendToPrinter()
    clearTex()
    kAcc = 0
    kTex = nil
    kData = nil
    kWidth = nil
    kHeight = nil
    coroutine.resume(coroutine.create(fetchImg))
  end

  if playdate.buttonJustPressed(playdate.kButtonRight) then
    clearTex()
    kAcc = 0
    kTex = nil
    kData = nil
    kWidth = nil
    kHeight = nil
    coroutine.resume(coroutine.create(fetchImg))
  end

  gfx.setBackgroundColor(gfx.kColorWhite)
  gfx.clear()

  if kData and not kTex then
    initTex(kWidth, kHeight)
    drawToTex()
  end

  if kTex then
    kTex:draw(0, -kAcc)
  end
end

init()
