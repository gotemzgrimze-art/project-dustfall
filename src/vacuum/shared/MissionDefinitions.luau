local ordered={
	{Id="FirstSweep",Title="First Sweep",Description="Clear your first path through lunar dust.",Kind="Collect",Required=20,Reward=25},
	{Id="DustDelivery",Title="Dust Delivery",Description="Deliver a full starter load through either selling method.",Kind="Sell",Required=30,Reward=35},
	{Id="LunarShift",Title="Lunar Shift",Description="Put in a longer cleaning shift on the Moon.",Kind="Collect",Required=100,Reward=100},
	{Id="BulkShipment",Title="Bulk Shipment",Description="Supply a bulk shipment of collected lunar material.",Kind="Sell",Required=200,Reward=150},
}
local definitions={Ordered=ordered,ById={},Range=12,SaveInterval=3,RequestCooldown=.5,
	CompletionSoundId=""} -- Insert only an uploaded sound this experience can use.
for index,item in ordered do item.Index=index;definitions.ById[item.Id]=item end
return definitions
