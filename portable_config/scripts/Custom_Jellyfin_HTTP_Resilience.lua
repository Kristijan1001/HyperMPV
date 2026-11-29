-- Base recovery for local Jellyfin static streams. The finite HTTP hook learns
-- each file's size and adds EOF-bounded requests, including TorBox proxy files.
local mp = require 'mp'
local options = {
    reconnect='1', reconnect_streamed='0', reconnect_on_network_error='1',
    reconnect_delay_max='2', timeout='5000000', rw_timeout='5000000', request_size='0',
    initial_request_size='0', short_seek_size='1', multiple_requests='0'
}

local function is_local_static_jellyfin(url)
    if type(url) ~= 'string' then return false end
    local authority, path, query = url:lower():match('^https?://([^/?#]+)(/[^?#]*)%?([^#]*)')
    if authority ~= 'localhost:8096' and authority ~= '127.0.0.1:8096' then return false end
    if not path:match('^/videos/[%x%-]+/stream$') then return false end
    for field in query:gmatch('[^&]+') do
        if field == 'static=true' then return true end
    end
    return false
end

mp.add_hook('on_load', 70, function()
    local url = mp.get_property('stream-open-filename', '')
    if url == '' then url = mp.get_property('path', '') end
    if not is_local_static_jellyfin(url) then return end
    local current = mp.get_property_native('options/stream-lavf-o', {})
    for name, value in pairs(options) do current[name] = value end
    mp.set_property_native('file-local-options/stream-lavf-o', current)
    mp.set_property_number('file-local-options/network-timeout', 15)
    mp.msg.info('Local Jellyfin static file: HTTP recovery enabled; awaiting per-file range limits')
end)
