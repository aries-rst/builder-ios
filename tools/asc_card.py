"""Заполняет карточку версии в App Store Connect. НИЧЕГО не отправляет на проверку.
MODE=read — только показать текущее; MODE=fill — заполнить."""
import os, re, time, json, glob, hashlib, jwt, requests
KID=os.environ["ASC_KEY_ID"]; ISS=os.environ["ASC_ISSUER_ID"]; KEY=os.environ["ASC_KEY"]; MODE=os.environ.get("MODE","read"); BUILD=os.environ.get("BUILD","")
APP="6834818658"; IAP="6834858645"; B="https://api.appstoreconnect.apple.com"; bad=[]
def H():
    return {"Authorization":"Bearer "+jwt.encode({"iss":ISS,"iat":int(time.time()),"exp":int(time.time())+900,"aud":"appstoreconnect-v1"},KEY,algorithm="ES256",headers={"kid":KID}),"Content-Type":"application/json"}
def raw(m,p,b=None):
    for i in range(4):
        r=requests.request(m,B+p,headers=H(),data=json.dumps(b) if b else None)
        if r.status_code<500 and r.status_code!=429: return r
        time.sleep(5*(i+1))
    return r
def call(m,p,b=None):
    r=raw(m,p,b)
    if r.status_code>=300: bad.append(f"{m} {p} {r.status_code}"); print("ERR",m,p,r.status_code,r.text[:500]); return {}
    return r.json() if r.text else {}
def patch(t,i,at): return call("PATCH",f"/v1/{t}/{i}",{"data":{"type":t,"id":i,"attributes":at}})
SITE="https://arestilabs.com"; T=json.load(open("store/card.json",encoding="utf8")); NOTES=open("store/review_notes.txt",encoding="utf8").read().strip()
EDIT=("PREPARE_FOR_SUBMISSION","DEVELOPER_REJECTED","REJECTED","METADATA_REJECTED","INVALID_BINARY")
vs=call("GET",f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
V=[x for x in vs if x["attributes"]["appStoreState"] in EDIT][0]; v=V["id"]; print("version",V["attributes"]["versionString"],V["attributes"]["appStoreState"],V["attributes"].get("releaseType"))
infos=call("GET",f"/v1/apps/{APP}/appInfos")["data"]; info=[a for a in infos if (a["attributes"].get("appStoreState") or a["attributes"].get("state")) in EDIT][0]["id"]
il={l["attributes"]["locale"]:l for l in call("GET",f"/v1/appInfos/{info}/appInfoLocalizations")["data"]}
vl={l["attributes"]["locale"]:l for l in call("GET",f"/v1/appStoreVersions/{v}/appStoreVersionLocalizations")["data"]}
rd=call("GET",f"/v1/appStoreVersions/{v}/appStoreReviewDetail").get("data"); age=call("GET",f"/v1/appInfos/{info}/ageRatingDeclaration").get("data")
def show():
    for d in (il,vl):
        for k,l in d.items(): print("LOC",k,json.dumps({a:(b if len(str(b))<90 else str(b)[:90]+"…") for a,b in l["attributes"].items()},ensure_ascii=False))
    a=(rd or {}).get("attributes",{}); print("REVIEW",{k:bool(x) for k,x in a.items()},"notes:",(a.get("notes") or "")[:200])
    print("AGE",{k:x for k,x in age["attributes"].items() if x not in ("NONE",False)})
show()
i=call("GET",f"/v2/inAppPurchases/{IAP}")["data"]["attributes"]; print("IAP",i["name"],i["productId"],i["state"],(i.get("reviewNote") or "")[:300])
iaploc=call("GET",f"/v2/inAppPurchases/{IAP}/inAppPurchaseLocalizations")["data"]
for l in iaploc: print("IAPLOC",l["attributes"])
pr=call("GET",f"/v1/inAppPurchasePriceSchedules/{IAP}/manualPrices?include=inAppPurchasePricePoint,territory&limit=5")
for x in pr.get("included",[]): print("IAPPRICE",x["type"],x["id"][:12] if x["type"]!="territories" else x["id"],x.get("attributes",{}).get("customerPrice"))
def builds(): return call("GET",f"/v1/builds?filter[app]={APP}&sort=-uploadedDate&limit=4")["data"]
bs=builds(); print("BUILDS",[(b["attributes"]["version"],b["attributes"]["processingState"]) for b in bs])
if MODE=="fill":
    for loc,c in T.items():
        a={"name":c["name"],"subtitle":c["sub"],"privacyPolicyUrl":SITE+"/privacy"}; patch("appInfoLocalizations",il[loc]["id"],a)
        a={"description":c["desc"],"keywords":c["kw"],"promotionalText":c["promo"],"supportUrl":SITE,"marketingUrl":SITE}; patch("appStoreVersionLocalizations",vl[loc]["id"],a)
        for l in iaploc:
            if l["attributes"]["locale"]==loc: patch("inAppPurchaseLocalizations",l["id"],{"name":c["iap"],"description":c["iapd"]})
    patch("appStoreReviewDetails",rd["id"],{"notes":NOTES})
    # возраст: в приложении есть реклама; недостающие новые вопросы Apple — «нет»
    at={"advertising":True,"datingAndRelationships":False,"sharedLocation":False}
    for _ in range(12):
        r=raw("PATCH",f"/v1/ageRatingDeclarations/{age['id']}",{"data":{"type":"ageRatingDeclarations","id":age["id"],"attributes":at}})
        if r.status_code<300: print("age ok",at); break
        print("age",r.status_code,r.text[:600]); m=[x for x in re.findall(r"attribute[s]? '?(\w+)'",r.text)+re.findall(r"attributes/(\w+)",r.text) if x not in at]
        if not m: bad.append("age rating"); break
        for x in m: at[x]=False
    # скриншоты
    for loc,pre in (("en-US","en"),("ru","ru")):
        fs=sorted(glob.glob(f"store/shots/{pre}_*.png")); assert 3<=len(fs)<=10,fs
        sets={s["attributes"]["screenshotDisplayType"]:s["id"] for s in call("GET",f"/v1/appStoreVersionLocalizations/{vl[loc]['id']}/appScreenshotSets")["data"]}; k="APP_IPHONE_65"
        st=sets.get(k) or call("POST","/v1/appScreenshotSets",{"data":{"type":"appScreenshotSets","attributes":{"screenshotDisplayType":k},"relationships":{"appStoreVersionLocalization":{"data":{"type":"appStoreVersionLocalizations","id":vl[loc]["id"]}}}}})["data"]["id"]
        for s in call("GET",f"/v1/appScreenshotSets/{st}/appScreenshots")["data"]: call("DELETE",f"/v1/appScreenshots/{s['id']}")
        ids=[]
        for f in fs:
            d=open(f,"rb").read(); r=call("POST","/v1/appScreenshots",{"data":{"type":"appScreenshots","attributes":{"fileName":os.path.basename(f),"fileSize":len(d)},"relationships":{"appScreenshotSet":{"data":{"type":"appScreenshotSets","id":st}}}}})["data"]
            for op in r["attributes"]["uploadOperations"]: requests.put(op["url"],headers={h["name"]:h["value"] for h in op["requestHeaders"]},data=d[op["offset"]:op["offset"]+op["length"]]).raise_for_status()
            patch("appScreenshots",r["id"],{"uploaded":True,"sourceFileChecksum":hashlib.md5(d).hexdigest()}); ids.append(r["id"])
        call("PATCH",f"/v1/appScreenshotSets/{st}/relationships/appScreenshots",{"data":[{"type":"appScreenshots","id":x} for x in ids]})
        for _ in range(12):
            sh=call("GET",f"/v1/appScreenshotSets/{st}/appScreenshots")["data"]; q=[(x["attributes"]["assetDeliveryState"] or {}).get("state") for x in sh]
            if all(x in("COMPLETE","FAILED") for x in q): break
            time.sleep(10)
        print("SHOTS",loc,k,q); 
        if set(q)!={"COMPLETE"}: bad.append("shots "+loc)
    if BUILD:
        for _ in range(60):
            ok=[b for b in builds() if b["attributes"]["version"]==BUILD]
            if ok and ok[0]["attributes"]["processingState"]!="PROCESSING": break
            time.sleep(30)
        print("BUILD",BUILD,[b["attributes"]["processingState"] for b in ok])
        if ok and ok[0]["attributes"].get("usesNonExemptEncryption") is None: patch("builds",ok[0]["id"],{"usesNonExemptEncryption":False})
        call("PATCH",f"/v1/appStoreVersions/{v}/relationships/build",{"data":{"type":"builds","id":ok[0]["id"]}})
        print("ATTACHED",call("GET",f"/v1/appStoreVersions/{v}/build")["data"]["attributes"]["version"])
print("PROBLEMS",bad)
