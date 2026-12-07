// LD mode, BD22 VR's own effects: what they draw. Particles only (no actors, no dynamic lights: cheap on Quest), textured
// with the soft glows in sprites/rsld3 (tools/rsld3/make_sprites.py), additive and fullbright, so they read in the dark
// and in 3D. QZD 17.3 has LevelLocals.SpawnParticle with a texture (doombase.zs FSpawnParticleParams).
class RSLD3_Gfx play
{
	static TextureID Tex(string n) { return TexMan.CheckForTexture(n, TexMan.Type_Any); }

	static void P(Vector3 at, TextureID tex, double size, int life, Vector3 vel = (0, 0, 0), double alpha = 1.0, double sizestep = 0, Vector3 accel = (0, 0, 0))
	{
		FSpawnParticleParams p;
		p.color1 = 0xFFFFFF;
		p.texture = tex;
		p.style = STYLE_Add;
		p.flags = SPF_FULLBRIGHT;
		p.lifetime = life;
		p.size = size;
		p.sizestep = sizestep;
		p.pos = at;
		p.vel = vel;
		p.accel = accel;
		p.startalpha = alpha;
		p.fadestep = -1;	// fades to nothing over its life
		p.startroll = 0; p.rollvel = 0; p.rollacc = 0;
		level.SpawnParticle(p);
	}

	// a straight line of particles every `step` units
	static void Line(Vector3 a, Vector3 b, TextureID tex, double size, int life, double step = 6, double alpha = 1.0)
	{
		Vector3 d = b - a;
		double l = d.Length();
		int n = clamp(int(l / max(step, 1.0)), 1, 96);
		for (int i = 0; i <= n; i++) P(a + d * (double(i) / n), tex, size, life, (0, 0, 0), alpha);
	}

	// a jagged bolt: the line cut in segments, each joint pushed sideways at random (never the ends)
	static void Bolt(Vector3 a, Vector3 b, TextureID tex, double jag = 7, int life = 5)
	{
		Vector3 d = b - a;
		double l = d.Length();
		if (l < 1) return;
		Vector3 u = d / l;
		int segs = clamp(int(l / 28), 3, 12);
		Vector3 prev = a;
		for (int i = 1; i <= segs; i++)
		{
			Vector3 nx = a + d * (double(i) / segs);
			if (i < segs)
			{
				Vector3 j = (frandom(-1, 1), frandom(-1, 1), frandom(-1, 1));
				j -= u * (j dot u);	// sideways only
				nx += j * jag;
			}
			Line(prev, nx, tex, frandom(4.0, 6.0), life, 4);	// dense enough to read as one line in the headset (rig frames: size 3 every 5 read as dots)
			prev = nx;
		}
		P(b, tex, 14, life - 1, (0, 0, 0), 1.0, -2);	// the strike
	}

	// sparks thrown out from a point
	static void Burst(Vector3 at, TextureID tex, int n, double speed, double size = 3, int life = 12, double grav = 0.15)
	{
		for (int i = 0; i < n; i++)
		{
			double an = frandom(0, 360), pt = frandom(-80, 80);
			Vector3 v = (cos(pt) * cos(an), cos(pt) * sin(an), sin(pt)) * speed * frandom(0.4, 1.0);
			P(at, tex, size * frandom(0.7, 1.3), life + random(-3, 3), v, 1.0, -0.1, (0, 0, -grav));
		}
	}

	// a flat ring around a point (radius r) at height z, tilt degrees out of the horizontal around the axis at `yaw`
	static void Ring(Vector3 c, double r, TextureID tex, int n, double size, int life, double tilt = 0, double yaw = 0, double spin = 0)
	{
		for (int i = 0; i < n; i++)
		{
			double a = 360.0 * i / n + spin;
			// a point of the circle in its own plane, tilted about the horizontal axis at `yaw`
			double x = cos(a) * r, y = sin(a) * r;
			double cy = cos(yaw), sy = sin(yaw);
			double lx = x * cy - y * sy * cos(tilt), ly = x * sy + y * cy * cos(tilt), lz = y * sin(tilt);
			P(c + (lx, ly, lz), tex, size, life);
		}
	}
}
