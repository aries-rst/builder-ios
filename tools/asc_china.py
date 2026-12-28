"""Убирает материковый Китай из стран продажи (остальные страны не трогает)."""
import os
os.environ["MODE"]="read"
exec(open("tools/asc_card.py",encoding="utf8").read().split("SITE=")[0])
av=call("GET",f"/v1/apps/{APP}/appAvailabilityV2")["data"]; print("new territories:",av["attributes"])
def terr():
    out={}; p=f"/v2/appAvailabilities/{av['id']}/territoryAvailabilities?include=territory&limit=200"
    for t in call("GET",p)["data"]: out[t["relationships"]["territory"]["data"]["id"]]=(t["id"],t["attributes"]["available"])
    return out
t=terr(); print("before",len(t),sum(x[1] for x in t.values()),"CHN",t["CHN"][1])
if t["CHN"][1]: patch("territoryAvailabilities",t["CHN"][0],{"available":False})
t=terr(); print("after",sum(x[1] for x in t.values()),"CHN",t["CHN"][1],"off:",[k for k,x in t.items() if not x[1]]); print("PROBLEMS",bad)
