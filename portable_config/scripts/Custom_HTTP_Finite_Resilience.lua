-- Adapt finite HTTP file reads to the response format of the actual endpoint.
-- No URLs or credentials are logged or retained in a persistent cache.
local mp = require 'mp'
local utils = require 'mp.utils'
local RANGE = 8388608
local generation, active, sequence = 0, nil, 0
local cache, cache_order = {}, {}
local recovery = {
    reconnect = '1', reconnect_streamed = '0', reconnect_on_network_error = '1',
    reconnect_delay_max = '2', timeout = '5000000', rw_timeout = '5000000',
    short_seek_size = '1', multiple_requests = '0'
}

local function copy(value)
    local result = {}
    if type(value) == 'table' then
        for key, item in pairs(value) do result[key] = item end
    end
    return result
end

local function current_url()
    local url = mp.get_property('stream-open-filename', '')
    if url == '' then url = mp.get_property('path', '') end
    return url
end

local function eligible(url)
    if type(url) ~= 'string' or url:find('[\r\n]') then return false end
    local authority, path, query = url:lower():match('^https?://([^/?#]+)([^?#]*)%??([^#]*)')
    if not authority then return false end
    if path:match('%.m3u8?$') or path:match('%.mpd$') or path:match('%.pls$') or
       path:match('%.ism[cl]?$') then return false end
    return true
end

local function quote(value)
    return '"' .. tostring(value):gsub('\\', '\\\\'):gsub('"', '\\"'):
        gsub('\r', '\\r'):gsub('\n', '\\n'):gsub('\t', '\\t') .. '"'
end

local function effective_request(url)
    local lavf = copy(mp.get_property_native('options/stream-lavf-o', {}))
    if tostring(lavf.seekable) == '0' or lavf.offset or lavf.end_offset then return nil end
    if (lavf.method and tostring(lavf.method):upper() ~= 'GET') or
       lavf.post_data ~= nil or lavf.auth_type ~= nil or
       (lavf.chunked_post ~= nil and tostring(lavf.chunked_post) ~= '0') then return nil end
    -- FFmpeg's inline Set-Cookie option differs from curl's cookie syntax.
    -- Leave these uncommon requests alone rather than probe with wrong auth.
    if lavf.cookies and lavf.cookies ~= '' then return nil end
    local headers = {}
    if lavf.headers and lavf.headers ~= '' then
        for line in (lavf.headers .. '\n'):gmatch('(.-)\r?\n') do
            if line ~= '' then headers[#headers + 1] = line end
        end
    else
        for _, line in ipairs(mp.get_property_native('options/http-header-fields', {}) or {}) do
            headers[#headers + 1] = line
        end
    end
    for _, line in ipairs(headers) do
        if type(line) ~= 'string' or line:lower():match('^%s*range%s*:') then return nil end
    end
    local agent = lavf.user_agent or mp.get_property('options/user-agent', '')
    local referrer = lavf.referer or mp.get_property('options/referrer', '')
    local proxy = lavf.http_proxy or mp.get_property('options/http-proxy', '')
    local ca_file = lavf.ca_file or mp.get_property('options/tls-ca-file', '')
    local cert_file = lavf.cert_file or mp.get_property('options/tls-cert-file', '')
    local key_file = lavf.key_file or mp.get_property('options/tls-key-file', '')
    local verify = mp.get_property_native('options/tls-verify', false)
    if lavf.tls_verify ~= nil then verify = tostring(lavf.tls_verify) ~= '0' end
    local cookie_file = ''
    if mp.get_property_native('options/cookies', false) then
        cookie_file = mp.get_property('options/cookies-file', '')
    end
    local lines = {'url = ' .. quote(url)}
    for _, line in ipairs(headers) do lines[#lines + 1] = 'header = ' .. quote(line) end
    if agent ~= '' then lines[#lines + 1] = 'user-agent = ' .. quote(agent) end
    if referrer ~= '' then lines[#lines + 1] = 'referer = ' .. quote(referrer) end
    if proxy ~= '' then lines[#lines + 1] = 'proxy = ' .. quote(proxy) end
    if not verify then lines[#lines + 1] = 'insecure' end
    if ca_file ~= '' then
        ca_file = mp.command_native({'expand-path', ca_file})
        lines[#lines + 1] = 'cacert = ' .. quote(ca_file)
    end
    if cert_file ~= '' then
        cert_file = mp.command_native({'expand-path', cert_file})
        lines[#lines + 1] = 'cert = ' .. quote(cert_file)
    end
    if key_file ~= '' then
        key_file = mp.command_native({'expand-path', key_file})
        lines[#lines + 1] = 'key = ' .. quote(key_file)
    end
    if cookie_file ~= '' then
        cookie_file = mp.command_native({'expand-path', cookie_file})
        lines[#lines + 1] = 'cookie = ' .. quote(cookie_file)
    end
    -- This key is kept only in this Lua process, never written or printed.
    return {base = lavf, config = table.concat(lines, '\n') .. '\n',
            key = table.concat(lines, '\n')}
end

local function classify(raw)
    local response = nil
    for line in (raw or ''):gmatch('[^\r\n]+') do
        local status = line:match('^HTTP/[%d%.]+%s+(%d+)')
        if status then
            response = {status = tonumber(status)}
        elseif response then
            local name, value = line:match('^([^:]+):%s*(.-)%s*$')
            if name then response[name:lower()] = value end
        end
    end
    if not response or response.status ~= 206 or response['icy-metaint'] then return nil end
    local content_type = (response['content-type'] or ''):lower()
    if content_type:find('mpegurl', 1, true) or content_type:find('dash+xml', 1, true) or
       content_type:find('text/', 1, true) or content_type:find('json', 1, true) then return nil end
    local encoding = (response['content-encoding'] or 'identity'):lower()
    if encoding ~= 'identity' then return nil end
    local first, last, total = (response['content-range'] or ''):match('^bytes%s+(%d+)%-(%d+)/(%d+)$')
    first, last, total = tonumber(first), tonumber(last), tonumber(total)
    if first ~= 0 or last ~= 1 or not total or total <= 1 then return nil end
    local kind = not response['transfer-encoding'] and tonumber(response['content-length']) == 2
        and 'ranges' or 'unbounded'
    return {kind = kind, total = total}
end

local function apply(request, mode)
    local lavf = copy(request.base)
    for name, value in pairs(recovery) do lavf[name] = value end
    lavf.request_size = mode.kind == 'ranges' and tostring(RANGE) or '0'
    lavf.initial_request_size = lavf.request_size
    -- Native FFmpeg request_size does not clamp requests to the discovered
    -- filesize. end_offset is required to keep MKV index seeks inside EOF.
    if mode.kind == 'ranges' then lavf.end_offset = string.format('%.0f', mode.total) end
    mp.set_property_native('file-local-options/stream-lavf-o', lavf)
    mp.msg.info(mode.kind == 'ranges' and 'Finite HTTP file: EOF-bounded range recovery enabled' or
        'Finite HTTP file: connection recovery enabled')
end

local function remember(key, mode)
    if not cache[key] then cache_order[#cache_order + 1] = key end
    cache[key] = {mode = mode, expires = mp.get_time() + 300}
    while #cache_order > 64 do cache[table.remove(cache_order, 1)] = nil end
end

local function finish(context, mode)
    if context.done then return end
    context.done = true
    if context.timer then context.timer:kill() end
    if context.file then os.remove(context.file); context.file = nil end
    if active == context then active = nil end
    if mode and context.generation == generation then
        local success = pcall(function()
            if current_url() ~= context.url then return end
            apply(context.request, mode)
            remember(context.request.key, mode)
        end)
        if not success then mp.msg.warn('HTTP recovery could not be applied; keeping player settings') end
    end
    pcall(function() context.hook:cont() end)
end

local function cancel()
    generation = generation + 1
    local context = active
    if not context then return end
    if context.job then pcall(mp.abort_async_command, context.job) end
    finish(context, nil)
end

local function temporary_config(content)
    local folder = os.getenv('TEMP') or os.getenv('TMP')
    if not folder or folder == '' then return nil end
    local pid = mp.get_property_number('pid', 0)
    for _ = 1, 100 do
        sequence = sequence + 1
        local path = folder .. '/mpv-http-preflight-' .. tostring(pid) .. '-' .. sequence .. '.cfg'
        local existing = io.open(path, 'rb')
        if existing then
            existing:close()
        else
            local file = io.open(path, 'wb')
            if not file then return nil end
            local written = file:write(content)
            file:close()
            if written then return path end
            os.remove(path)
            return nil
        end
    end
    return nil
end

mp.add_hook('on_load', 90, function(hook)
    cancel()
    local url = current_url()
    if not eligible(url) then return end
    local request_ok, request = pcall(effective_request, url)
    if not request_ok or not request then return end
    local previous = cache[request.key]
    if previous and previous.expires > mp.get_time() then pcall(apply, request, previous.mode); return end
    local path = temporary_config(request.config)
    if not path then return end
    hook:defer()
    local context = {hook = hook, generation = generation, url = url, request = request, file = path}
    active = context
    local executable = (os.getenv('SystemRoot') or 'C:/Windows') .. '/System32/curl.exe'
    local spawned, job = pcall(mp.command_native_async, {name = 'subprocess', playback_only = true,
        capture_stdout = true, capture_stderr = true, capture_size = 131072,
        args = {executable, '--disable', '--config', path, '--http1.1', '--location',
            '--max-redirs', '8', '--proto', '=http,https', '--proto-redir', '=http,https',
            '--dump-header', '-', '--output', 'NUL', '--max-filesize', '1',
            '--range', '0-1', '--connect-timeout', '2', '--max-time', '5', '--silent'}},
        function(success, result)
            local mode = nil
            if success and result and (result.status == 0 or result.status == 63) then
                mode = classify(result.stdout)
            end
            finish(context, mode)
        end)
    if not spawned then finish(context, nil); return end
    context.job = job
    context.timer = mp.add_timeout(5.5, function()
        if context.done then return end
        if context.job then pcall(mp.abort_async_command, context.job) end
        finish(context, nil)
    end)
end)
mp.register_event('end-file', cancel)
mp.register_event('shutdown', cancel)
