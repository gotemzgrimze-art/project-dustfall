local Definitions=require(script.Parent.EventDefinitions)
local Selector={}
function Selector.eligible(level)
 local result={}
 for _,item in Definitions.Ordered do if level>=item.MinLevel then table.insert(result,item) end end
 return result
end
-- RNG is injected so the same rarity and repeat rules can be verified without Studio.
function Selector.choose(level,previous,random)
 random=random or math.random
 local eligible=Selector.eligible(level)
 if #eligible==0 then return nil end
 local alternatives={}
 for _,item in eligible do if item.Id~=previous then table.insert(alternatives,item) end end
 if #alternatives>0 then eligible=alternatives end
 local buckets={};local weight=0
 for _,rarity in {"Common","Uncommon","Rare","Legendary"} do
  local items={}
  for _,item in eligible do if item.Rarity==rarity then table.insert(items,item) end end
  if #items>0 then weight+=Definitions.Weights[rarity];table.insert(buckets,{items=items,weight=Definitions.Weights[rarity]}) end
 end
 local roll=random()*weight
 for _,bucket in buckets do
  roll-=bucket.weight
  if roll<=0 then return bucket.items[math.clamp(math.floor(random()*#bucket.items)+1,1,#bucket.items)] end
 end
 return buckets[#buckets].items[#buckets[#buckets].items]
end
return Selector
