-- Offline adapter for the packaged router. Lua 5.3+ and Python 3 on POSIX.
-- WoW supplies the codec and the addon loader itself. No routing is simulated.
local function quote(value)
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

-- One local Python process supplies the two binary codecs via a request FIFO
-- and stdout. Length prefixes preserve NUL bytes and newlines in map data.
local worker = [=[
import base64, os, sys, tempfile, zlib
out = sys.stdout.buffer
with tempfile.TemporaryDirectory(prefix="ezpex-codec-") as directory:
    path = os.path.join(directory, "request")
    os.mkfifo(path, 0o600)
    print(path, flush=True)
    with open(path, "rb") as pipe:
        os.unlink(path)
        for line in pipe:
            codec, size = line.split()
            data = pipe.read(int(size))
            try:
                raw = zlib.decompress(data) if codec == b"z" else base64.b64decode(data, validate=True)
            except ValueError:
                out.write(b"-1\n")
            except zlib.error:
                out.write(b"-1\n")
            else:
                out.write(b"%d\n" % len(raw) + raw)
            out.flush()
]=]

local function codecs()
    local output, request
    local function decode(mode, data)
        if not request then
            output = assert(io.popen("python3 -u -c " .. quote(worker), "r"))
            local name = assert(output:read("*l"), "Python codec failed to start")
            request = assert(io.open(name, "wb"))
        end
        assert(request:write(mode, " ", #data, "\n", data))
        assert(request:flush())
        local length = assert(tonumber(output:read("*l")), "Python codec stopped")
        if length == -1 then return nil end
        if length == 0 then return "" end
        local bytes = assert(output:read(length))
        assert(#bytes == length, "truncated Python codec response")
        return bytes
    end
    return {
        DecodeBase64 = function(data) return decode("b", data) end,
        DecompressString = function(data, method)
            assert(method == 1, "unsupported compression method")
            return decode("z", data)
        end,
    }, function()
        if request then
            request:close()
            output:close()
            request, output = nil, nil
        end
    end
end

return function(root, locale)
    local encoding, close = codecs()
    local env = setmetatable({
        Enum = { CompressionMethod = { Zlib = 1 } },
        C_EncodingUtil = encoding,
        unpack = table.unpack,
        GetTime = os.clock,
        -- The offline scenarios check French captions; a test may override it.
        GetLocale = function() return locale or "frFR" end,
    }, { __index = _G })
    env._G = env

    local loaded = {}
    local function loadAddon(name)
        if loaded[name] then return true end
        local folder = root .. "/" .. name .. "/"
        local ns = {}
        for entry in io.lines(folder .. name .. ".toc") do
            local line = entry:gsub("\\", "/"):match("^%s*(.-)%s*$")
            -- The UI has its own frame/event harness and needs WoW APIs.
            if line:match("%.lua$") and (line ~= "client.lua" or env.CreateFrame) then
                assert(loadfile(folder .. line, "t", env))(name, ns)
            end
        end
        loaded[name] = ns
        return true
    end
    env.C_AddOns = { LoadAddOn = loadAddon }
    loadAddon("EZpex")
    local ns = loaded.EZpex
    ns.CloseRuntime = close
    return ns, env
end
