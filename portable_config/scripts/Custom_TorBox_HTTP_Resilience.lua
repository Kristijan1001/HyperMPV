-- HTTP recovery for directly opened finite TorBox CDN links.
-- Official domain list: https://support.torbox.app/en/articles/13181686-accessing-torbox-with-nextdns
local mp = require 'mp'
local domains = {
    'tb-cdn.cx', 'tb-cdn.io', 'tb-cdn.pw', 'tb-cdn.sh',
    'tb-cdn.st', 'tb-cdn.to', 'tb-cdn.earth', 'torbox.app'
}
local options = {
    reconnect='1', reconnect_streamed='0', reconnect_on_network_error='1',
    reconnect_delay_max='2', timeout='5000000', rw_timeout='5000000',
    request_size='0', initial_request_size='0', short_seek_size='1', multiple_requests='0'
}

local function is_torbox_file(url)
    if type(url) ~= 'string' then return false end
    local authority, path = url:lower():match('^https?://([^/?#]+)([^?#]*)')
    if not authority then return false end
    local host = authority:gsub('^.*@', ''):match('^([^:]+)')
    if not host then return false end
    host = host:gsub('%.$', '')
    if path:match('%.m3u8$') or path:match('%.mpd$') then return false end
    -- Preserve ordinary API requests; the download permalink redirects to CDN.
    if host == 'api.torbox.app' then
        return path:match('^/v1/api/[^/]+/requestdl$') ~= nil
    end
    for _, domain in ipairs(domains) do
        if host == domain or host:sub(-#domain - 1) == '.' .. domain then
            return true
        end
    end
    return false
end

-- The existing torbox:// resolver runs at priority 50. Read its resolved URL
-- afterward, and also cover a normal direct HTTPS URL opened without that script.
mp.add_hook('on_load', 60, function()
    local url = mp.get_property('stream-open-filename', '')
    if url == '' then url = mp.get_property('path', '') end
    if not is_torbox_file(url) then return end
    local current = mp.get_property_native('options/stream-lavf-o', {})
    for name, value in pairs(options) do current[name] = value end
    mp.set_property_native('file-local-options/stream-lavf-o', current)
    mp.set_property_number('file-local-options/network-timeout', 15)
    mp.msg.info('TorBox finite stream: HTTP byte recovery enabled')
end)
