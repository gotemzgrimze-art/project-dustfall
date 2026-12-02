-- Pure accounting for temporary deposits. No permanent cleaning masks or score.
local State={}
function State.take(event,site,patch,limit)
 if event.phase~="ACTIVE" or patch.remaining<=0 or limit<=0 then return 0 end
 assert(limit%1==0 and limit>=0 and patch.remaining<=site.remaining and site.remaining<=site.total)
 local amount=math.min(limit,patch.remaining)
 patch.remaining-=amount
 site.remaining-=amount
 event.cleaned+=amount
 assert(patch.remaining>=0 and site.remaining>=0 and event.cleaned<=event.definition.Dust)
 return amount
end
return State
