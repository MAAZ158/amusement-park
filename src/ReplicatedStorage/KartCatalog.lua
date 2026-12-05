-- Kart skins and prices. The client reads this for display only: the server (ShopServer)
-- looks up the price itself for every purchase and never trusts one sent by a client.
local KartCatalog = {}

KartCatalog.DISCOUNT = 0.5 -- a discount token (day-7 streak reward) takes this fraction off one purchase

KartCatalog.Skins = {
	{ id = "Blaze", name = "Blaze", price = 0, order = 1 }, -- default, owned by everyone
	{ id = "Frost", name = "Frost", price = 120, order = 2 },
	{ id = "Lime", name = "Lime Rocket", price = 120, order = 3 },
	{ id = "Royal", name = "Royal", price = 400, order = 4 },
}

local byId = {}
for _, s in KartCatalog.Skins do
	byId[s.id] = s
end

function KartCatalog.get(id)
	return type(id) == "string" and byId[id] or nil
end

-- price after an optional discount token
function KartCatalog.priceFor(skin, hasToken)
	if hasToken and skin.price > 0 then
		return math.max(1, math.ceil(skin.price * (1 - KartCatalog.DISCOUNT)))
	end
	return skin.price
end

return KartCatalog
