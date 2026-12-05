-- Thrilltopia Café menu. Shared by the server (what can be ordered), the TVs and the order screen.
local Menu = {}

Menu.Categories = {
	{
		id = "drinks", title = "COFFEE & DRINKS", emoji = "☕", color = Color3.fromRGB(255, 140, 90),
		items = {
			{ key = "Latte", name = "Caramel Latte", emoji = "☕", desc = "Silky espresso, steamed milk, caramel swirl", price = 8, tag = "BEST SELLER" },
			{ key = "Cappuccino", name = "Cappuccino", emoji = "🥛", desc = "Double shot under a cloud of foam", price = 8 },
			{ key = "HotChoc", name = "Hot Chocolate", emoji = "🍫", desc = "Whipped cream and a marshmallow hat", price = 8 },
			{ key = "IceTea", name = "Peach Iced Tea", emoji = "🍑", desc = "Chilled, sweet and super refreshing", price = 7 },
			{ key = "Smoothie", name = "Strawberry Smoothie", emoji = "🍓", desc = "Blended berries with a cherry on top", price = 9, tag = "NEW" },
			{ key = "Lemonade", name = "Fizzy Lemonade", emoji = "🍋", desc = "Sparkling and zingy, made to order", price = 7 },
		},
	},
	{
		id = "meals", title = "HOT FOOD", emoji = "🍔", color = Color3.fromRGB(255, 90, 90),
		items = {
			{ key = "Burger", name = "Mega Cheeseburger", emoji = "🍔", desc = "Double melt cheese, lettuce, tomato, sesame bun", price = 14, tag = "BEST SELLER" },
			{ key = "Pizza", name = "Pepperoni Pizza", emoji = "🍕", desc = "Wood-fired slice with crispy pepperoni", price = 12 },
			{ key = "Fries", name = "Crispy Fries", emoji = "🍟", desc = "Golden, salty and bottomless crunch", price = 8 },
			{ key = "HotDog", name = "Park Hot Dog", emoji = "🌭", desc = "The classic, loaded with mustard", price = 6 },
		},
	},
	{
		id = "sweets", title = "SWEET TREATS", emoji = "🍩", color = Color3.fromRGB(255, 120, 190),
		items = {
			{ key = "Donut", name = "Rainbow Donut", emoji = "🍩", desc = "Pink glaze and a shower of sprinkles", price = 6, tag = "NEW" },
			{ key = "Cake", name = "Choco Cake Slice", emoji = "🍰", desc = "Three layers of chocolate heaven", price = 10 },
			{ key = "Cookie", name = "Choc Chip Cookie", emoji = "🍪", desc = "Baked fresh, gooey in the middle", price = 5 },
			{ key = "IceCream", name = "Ice Cream Cone", emoji = "🍦", desc = "Two scoops, one cherry", price = 6 },
			{ key = "CottonCandy", name = "Cotton Candy", emoji = "🍭", desc = "Fluffy carnival clouds on a stick", price = 5 },
		},
	},
}

Menu.Items = {}
for _, cat in Menu.Categories do
	for _, item in cat.items do
		item.category = cat.id
		Menu.Items[item.key] = item
	end
end

-- Little promo lines for the scrolling ticker
Menu.Ticker = {
	"☕  FRESH COFFEE ALL DAY",
	"🍔  TRY THE MEGA CHEESEBURGER",
	"🍩  RAINBOW DONUTS BAKED EVERY HOUR",
	"🪑  SIT ANYWHERE — WE BRING IT TO YOUR TABLE",
	"🎢  REFUEL BETWEEN RIDES AT THRILLTOPIA CAFÉ",
}

return Menu
