local function catalog()
    local ok, value =
        pcall(json.decode, LoadResourceFile(cache.resource, 'config/coin-packages.json') or '{}')
    if not ok or type(value) ~= 'table' or type(value.packages) ~= 'table' then
        return { currency = 'USD', packages = {} }
    end
    return value
end

local function packageUrl(value)
    if type(value) ~= 'string' then
        return nil
    end
    local host = value:match('^https://([%w%.%-]+)[/]')
    if not host or host:lower() == 'creator.tebex.io' then
        return nil
    end
    return value
end

RegisterNUICallback('getCoinPackages', function(_, cb)
    local config = catalog()
    local sale = config.sale or {}
    local active = sale.enabled == true
        and ((tonumber(sale.endsAt) or 0) == 0 or (tonumber(sale.endsAt) or 0) > GetCloudTimeAsInt())
    local result = { currency = config.currency or 'USD', saleLabel = sale.label or 'SALE', packages = {} }
    for _, item in ipairs(config.packages) do
        local base = tonumber(item.price)
        local price = base
        if base and base >= 0 and tonumber(item.coins) and tonumber(item.coins) > 0 then
            if active then
                price = tonumber(item.salePrice)
                    or base * (1 - math.max(0, math.min(100, tonumber(sale.percent) or 0)) / 100)
            end
            result.packages[#result.packages + 1] = {
                id = tostring(item.id),
                coins = tonumber(item.coins),
                originalPrice = base,
                price = math.floor(math.max(0, math.min(base, price)) * 100 + 0.5) / 100,
                available = packageUrl(item.url) ~= nil,
            }
        end
    end
    cb(result)
end)

RegisterNUICallback('openCoinPackage', function(id, cb)
    if not CanUsePauseOrRankedMenu(cb) then
        return
    end
    for _, item in ipairs(catalog().packages) do
        if tostring(item.id) == id then
            local url = packageUrl(item.url)
            if url then
                SendNUIMessage({ action = 'nyrai:openStore', url = url })
                return cb(true)
            end
            break
        end
    end
    cb(false)
end)
