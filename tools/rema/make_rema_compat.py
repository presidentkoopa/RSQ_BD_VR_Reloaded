# make_rema_compat.py <03_BD22_VR-Reloaded_X.pk3> <03r_..._REMA.pk3> -- the REMA compat pk3 for this release.
# REMA (UZDXREMA) draws the guns in the world, in RS Avatar's hand, sized to that hand (RS Avatar's VRGUNFIT).
# This writes ONLY the scripts that must follow the drawn gun (shots, casings, the flamethrower tip, scope lenses,
# hand reloads), at the pk3's own paths: loaded right after the release pk3, they replace those files.
# The edits are UZDXREMA tools/claude_bridge/scripts/rsq_rema_tables.py's (owner-approved in the headset on
# 2026-11-13 with 2.0.4v); each must match exactly, or this refuses and writes nothing.
# REMA only: VRGunFit does not exist on QuestZDoom.
import os, sys, zipfile
src, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
if os.path.exists(out):
    print("refused: %s exists -- pick a new name" % out); sys.exit(2)

HELPER = '''

// [REMA GUNFIT] REMA draws the guns sized to the avatar's hand; the engine (VRGunFit, the VRGUNFIT lump) says how.
class RSQ_RemaFit
{
	// a point of a gun table (cm, the weapon controller's frame), where REMA draws it
	clearscope static Vector3 Pt(Weapon w, Vector3 p)
	{
		return w ? VRGunFit.Sized(w.GetClass(), p) : p;
	}

	// the reverse: a real point in the controller's frame, in the table's own space
	clearscope static Vector3 Table(Weapon w, Vector3 p)
	{
		if (!w)
			return p;
		bool ok; Vector3 s;
		[ok, s] = VRGunFit.Socket(w.GetClass());
		double k = VRGunFit.Size();
		return (ok && k > 0) ? s + (p - s) / k : p;
	}
}
'''
GEO_FIELD = ("\tVector3 F, L, U, oF, oL, oU;\n",
             "\tVector3 F, L, U, oF, oL, oU;\n\tclass<Weapon> remaGun;\t// [REMA GUNFIT] the gun these frames are for\n")
GEO_OFF = ("\t\toffLocal = ToGun(RSVR_VRHand.OffPos(mo) - RSVR_VRHand.HandPos(mo));\n",
           "\t\tremaGun = mo.player.ReadyWeapon ? mo.player.ReadyWeapon.GetClass() : null;\t// [REMA GUNFIT]\n"
           "\t\toffLocal = RSQ_RemaFit.Table(mo.player.ReadyWeapon, ToGun(RSVR_VRHand.OffPos(mo) - RSVR_VRHand.HandPos(mo)));\n")
GEO_PT = ("\tVector3 FromGun(Vector3 c)\n",
          "\t// [REMA GUNFIT] a POINT of the gun's table -> world offset from the gun hand (FromGun is for directions)\n"
          "\tVector3 FromGunPt(Vector3 c)\n\t{\n\t\treturn FromGun(remaGun ? VRGunFit.Sized(remaGun, c) : c);\n\t}\n\n"
          "\tVector3 FromGun(Vector3 c)\n")
PT_OWN = ("RSVR_VRHand.HandPos(mo) + FromGun(", "RSVR_VRHand.HandPos(mo) + FromGunPt(")
PT_GEO = ("RSVR_VRHand.HandPos(mo) + geo.FromGun(", "RSVR_VRHand.HandPos(mo) + geo.FromGunPt(")

# file -> [(old, new, how many times old must occur)]
EDITS = {
 "zscript/rsq/muzzle.zs": [
  ("static Vector3 Muzzle(Weapon w)",
   "// [REMA GUNFIT] each row goes to the drawn gun\n"
   "\tstatic Vector3 Muzzle(Weapon w)\n\t{\n\t\tVector3 m = MuzzleRaw(w);\n\t\tif (!w || m == (0, 0, 0))\n\t\t\treturn m;\n"
   "\t\treturn VRGunFit.Sized(w.GetClass(), m);\n\t}\n\n\tstatic Vector3 MuzzleRaw(Weapon w)", 1)],
 "zscript/rsq/casings.zs": [
  ("\t\tVector3 port = Port(w);\n",
   "\t\tVector3 port = Port(w);\n\t\tif (port != (0, 0, 0))\n\t\t\tport = RSQ_RemaFit.Pt(w, port);\t// [REMA GUNFIT]\n", 1)],
 "zscript/rsq/flamespout.zs": [
  ("\t\tVector3 w3 = fc ? (F * FCF + L * FCL + U * FCU) * (vu / 100.0) : (F * TIPF + L * TIPL + U * TIPU) * (vu / 100.0);\n",
   "\t\tVector3 tipFlu = fc ? (FCF, FCL, FCU) : (TIPF, TIPL, TIPU);\n"
   "\t\ttipFlu = RSQ_RemaFit.Pt(mo.player.ReadyWeapon, tipFlu);\t// [REMA GUNFIT]\n"
   "\t\tVector3 w3 = (F * tipFlu.x + L * tipFlu.y + U * tipFlu.z) * (vu / 100.0);\n", 1)],
 "zscript/rsq/scope.zs": [
  ("\t\treturn i > 0 && i < f.Size() ? (f[i], l[i], u[i]) : (0, 0, 0);\n",
   "\t\tif (i <= 0 || i >= f.Size())\n\t\t\treturn (0, 0, 0);\n"
   "\t\tVector3 v = (f[i], l[i], u[i]);\t// [REMA GUNFIT] the lens of the drawn gun (Index: 1 RailGun, 2 Sniper)\n"
   "\t\tif (i == 1)\n\t\t\treturn VRGunFit.Sized('RailGun', v);\n\t\treturn VRGunFit.Sized('Sniper', v);\n", 1),
  ("\t\treturn i > 0 && i < v.Size() ? v[i] : 0;\n",
   "\t\treturn i > 0 && i < v.Size() ? v[i] * VRGunFit.Size() : 0;\t// [REMA GUNFIT]\n", 1)],
 "zscript/rsr/vreload.zs": [GEO_FIELD + (1,), GEO_OFF + (1,), GEO_PT + (1,), PT_OWN + (2,)],
 "zscript/rsr/rsr_break.zs": [GEO_FIELD + (1,), GEO_OFF + (1,), GEO_PT + (1,), PT_OWN + (3,)],
 "zscript/rsr/rsr_pump.zs": [PT_GEO + (2,)],
 "zscript/rsr/rsr_m203.zs": [PT_GEO + (1,)],
}


README = ("BD22 VR Reloaded for REMA: the compat pk3. Load it right AFTER %s.\n"
          "REMA only. See REMA.md in the BD22 VR Reloaded repo.\n")
seen = set()
try:
    with zipfile.ZipFile(src) as zi, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zo:
        for it in zi.infolist():
            name = it.filename.replace("\\", "/")
            key = next((k for k in EDITS if name.lower().endswith(k)), None)
            if not key:
                continue
            text = zi.read(it.filename).decode("utf-8")
            crlf = "\r\n" in text
            if crlf: text = text.replace("\r\n", "\n")
            if "REMA GUNFIT" in text or "VRGunFit" in text:
                raise SystemExit("refused: %s is already patched" % name)
            for old, new, want in EDITS[key]:
                n = text.count(old)
                if n != want:
                    raise SystemExit("refused: %s: expected %d of %r, found %d" % (name, want, old.strip()[:70], n))
                text = text.replace(old, new)
            if key.endswith("muzzle.zs"): text = text.rstrip("\n") + "\n" + HELPER
            if crlf: text = text.replace("\n", "\r\n")
            zo.writestr(it.filename, text.encode("utf-8"))
            seen.add(key)
            print("patched %s (%d edit(s))" % (name, len(EDITS[key])))
        zo.writestr("README_REMA.txt", README % os.path.basename(src))
    missing = sorted(set(EDITS) - seen)
    if missing:
        raise SystemExit("refused: not in the pk3: %s" % ", ".join(missing))
except SystemExit as e:
    if os.path.exists(out): os.remove(out)
    print(e); sys.exit(3)
print("wrote %s: %d bytes, %d scripts" % (out, os.path.getsize(out), len(seen)))
