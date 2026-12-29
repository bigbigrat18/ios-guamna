/*
 * guamna-run, boot-arg sweetusb=4: give the USB network interface en2 (kernel patch 0115) a network
 * service with DHCP, as Settings would for a new Ethernet adapter. configd lists en2 and Settings
 * shows "Ethernet", but no service with an IPv4 method was ever made for it, so IPConfiguration
 * never asked for an address. Done with SystemConfiguration's SCNetworkConfiguration API (public on
 * macOS, present on iOS), loaded with dlopen: the Linux build has no SDK. Runs in a child process so
 * the daemon guamna-run stands in for is not held up. Prints "GUAMNA NET: ..." on the console.
 */
typedef const void *CFTypeRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFArray *CFArrayRef;
typedef const struct __CFDictionary *CFDictionaryRef;
typedef long CFIndex;
typedef unsigned char Boolean;
typedef CFTypeRef SCRef;

void *dlopen(const char *, int);
void *dlsym(void *, const char *);
pid_t fork(void);
void _exit(int) __attribute__((noreturn));

static struct {
	CFStringRef (*str)(CFTypeRef, const char *, uint32_t);
	Boolean (*cstr)(CFStringRef, char *, CFIndex, uint32_t);
	CFIndex (*count)(CFArrayRef);
	CFTypeRef (*at)(CFArrayRef, CFIndex);
	void (*release)(CFTypeRef);
	Boolean (*equal)(CFTypeRef, CFTypeRef);
	CFTypeRef (*dget)(CFDictionaryRef, CFTypeRef);
	CFDictionaryRef (*dcreate)(CFTypeRef, const void **, const void **, CFIndex, const void *, const void *);
	const void *dkeycb, *dvalcb;

	SCRef (*prefs_create)(CFTypeRef, CFStringRef, CFStringRef);
	Boolean (*prefs_lock)(SCRef, Boolean);
	Boolean (*prefs_unlock)(SCRef);
	Boolean (*prefs_commit)(SCRef);
	Boolean (*prefs_apply)(SCRef);
	int (*error)(void);
	const char *(*error_string)(int);
	CFArrayRef (*if_all)(void);
	CFStringRef (*if_bsd)(SCRef);
	SCRef (*set_current)(SCRef);
	SCRef (*set_create)(SCRef);
	Boolean (*set_name)(SCRef, CFStringRef);
	Boolean (*set_make_current)(SCRef);
	CFArrayRef (*set_services)(SCRef);
	Boolean (*set_add)(SCRef, SCRef);
	SCRef (*svc_create)(SCRef, SCRef);
	Boolean (*svc_default)(SCRef);
	Boolean (*svc_name)(SCRef, CFStringRef);
	SCRef (*svc_if)(SCRef);
	Boolean (*svc_enabled)(SCRef);
	Boolean (*svc_set_enabled)(SCRef, Boolean);
	SCRef (*svc_proto)(SCRef, CFStringRef);
	Boolean (*svc_add_proto)(SCRef, CFStringRef);
	CFDictionaryRef (*proto_get)(SCRef);
	Boolean (*proto_set)(SCRef, CFDictionaryRef);
	Boolean (*proto_set_enabled)(SCRef, Boolean);
} sc;

#define UTF8 0x08000100u

static CFStringRef
S(const char *c)
{
	return sc.str(NULL, c, UTF8);
}

static const char *
C(CFTypeRef s, char *buf, int room)
{
	if (s == NULL || !sc.cstr((CFStringRef)s, buf, room, UTF8)) {
		strlcpy(buf, "-", room);
	}
	return buf;
}

static bool
net_load(int console)
{
	void *cf = dlopen("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation", 1);
	void *scf = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", 1);
	if (cf == NULL || scf == NULL) {
		dprintf(console, "GUAMNA NET: cannot load CoreFoundation/SystemConfiguration\n");
		return false;
	}
#define F(field, lib, name) if ((*(void **)&sc.field = dlsym(lib, name)) == NULL) { \
		dprintf(console, "GUAMNA NET: no %s\n", name); return false; }
	F(str, cf, "CFStringCreateWithCString");
	F(cstr, cf, "CFStringGetCString");
	F(count, cf, "CFArrayGetCount");
	F(at, cf, "CFArrayGetValueAtIndex");
	F(release, cf, "CFRelease");
	F(equal, cf, "CFEqual");
	F(dget, cf, "CFDictionaryGetValue");
	F(dcreate, cf, "CFDictionaryCreate");
	F(dkeycb, cf, "kCFTypeDictionaryKeyCallBacks");
	F(dvalcb, cf, "kCFTypeDictionaryValueCallBacks");
	F(prefs_create, scf, "SCPreferencesCreate");
	F(prefs_lock, scf, "SCPreferencesLock");
	F(prefs_unlock, scf, "SCPreferencesUnlock");
	F(prefs_commit, scf, "SCPreferencesCommitChanges");
	F(prefs_apply, scf, "SCPreferencesApplyChanges");
	F(error, scf, "SCError");
	F(error_string, scf, "SCErrorString");
	F(if_all, scf, "SCNetworkInterfaceCopyAll");
	F(if_bsd, scf, "SCNetworkInterfaceGetBSDName");
	F(set_current, scf, "SCNetworkSetCopyCurrent");
	F(set_create, scf, "SCNetworkSetCreate");
	F(set_name, scf, "SCNetworkSetSetName");
	F(set_make_current, scf, "SCNetworkSetSetCurrent");
	F(set_services, scf, "SCNetworkSetCopyServices");
	F(set_add, scf, "SCNetworkSetAddService");
	F(svc_create, scf, "SCNetworkServiceCreate");
	F(svc_default, scf, "SCNetworkServiceEstablishDefaultConfiguration");
	F(svc_name, scf, "SCNetworkServiceSetName");
	F(svc_if, scf, "SCNetworkServiceGetInterface");
	F(svc_enabled, scf, "SCNetworkServiceGetEnabled");
	F(svc_set_enabled, scf, "SCNetworkServiceSetEnabled");
	F(svc_proto, scf, "SCNetworkServiceCopyProtocol");
	F(svc_add_proto, scf, "SCNetworkServiceAddProtocolType");
	F(proto_get, scf, "SCNetworkProtocolGetConfiguration");
	F(proto_set, scf, "SCNetworkProtocolSetConfiguration");
	F(proto_set_enabled, scf, "SCNetworkProtocolSetEnabled");
#undef F
	return true;
}

static const char *
sc_err(void)
{
	return sc.error_string(sc.error());
}

static void
net_setup(int console)
{
	char a[64], b[64];
	SCRef iface = NULL;
	CFArrayRef all = NULL;
	CFStringRef en2, ipv4, method_key, dhcp;

	if (!net_load(console)) {
		return;
	}
	en2 = S("en2");
	ipv4 = S("IPv4");
	method_key = S("ConfigMethod");
	dhcp = S("DHCP");
	/* configd lists interfaces once the registry is quiet: wait for en2, 3 minutes at most */
	for (int i = 0; i < 36 && iface == NULL; i++) {
		if (all != NULL) {
			sc.release(all);
		}
		all = sc.if_all();
		for (CFIndex k = 0; all != NULL && k < sc.count(all); k++) {
			SCRef x = sc.at(all, k);
			CFStringRef bsd = sc.if_bsd(x);
			if (bsd != NULL && sc.equal(bsd, en2)) {
				iface = x;
			}
		}
		if (iface == NULL) {
			sleep(5);
		}
	}
	if (iface == NULL) {
		dprintf(console, "GUAMNA NET: en2 is not among SystemConfiguration's interfaces\n");
		return;
	}
	SCRef prefs = sc.prefs_create(NULL, S("guamna-run"), NULL);
	if (prefs == NULL || !sc.prefs_lock(prefs, 1)) {
		dprintf(console, "GUAMNA NET: preferences: %s\n", sc_err());
		return;
	}
	bool changed = false;
	SCRef set = sc.set_current(prefs);
	if (set == NULL) {
		set = sc.set_create(prefs);
		if (set == NULL) {
			dprintf(console, "GUAMNA NET: no set and cannot make one: %s\n", sc_err());
			sc.prefs_unlock(prefs);
			return;
		}
		sc.set_name(set, S("Automatic"));
		sc.set_make_current(set);
		changed = true;
		dprintf(console, "GUAMNA NET: made the set \"Automatic\"\n");
	}
	SCRef svc = NULL;
	CFArrayRef services = sc.set_services(set);
	for (CFIndex k = 0; services != NULL && k < sc.count(services); k++) {
		SCRef x = sc.at(services, k);
		SCRef xi = sc.svc_if(x);
		CFStringRef bsd = xi != NULL ? sc.if_bsd(xi) : NULL;
		SCRef p = sc.svc_proto(x, ipv4);
		CFDictionaryRef cfg = p != NULL ? sc.proto_get(p) : NULL;
		dprintf(console, "GUAMNA NET: service on %s, %s, IPv4 %s\n", C(bsd, a, sizeof(a)),
		    sc.svc_enabled(x) ? "enabled" : "disabled", C(cfg ? sc.dget(cfg, method_key) : NULL, b, sizeof(b)));
		if (p != NULL) {
			sc.release(p);
		}
		if (bsd != NULL && sc.equal(bsd, en2)) {
			svc = x;
		}
	}
	if (svc == NULL) {
		svc = sc.svc_create(prefs, iface);
		if (svc == NULL || !sc.svc_default(svc) || !sc.set_add(set, svc)) {
			dprintf(console, "GUAMNA NET: cannot add a service for en2: %s\n", sc_err());
			sc.prefs_unlock(prefs);
			return;
		}
		sc.svc_name(svc, S("USB Ethernet"));
		changed = true;
		dprintf(console, "GUAMNA NET: added the service \"USB Ethernet\" on en2\n");
	}
	if (!sc.svc_enabled(svc)) {
		sc.svc_set_enabled(svc, 1);
		changed = true;
	}
	SCRef p = sc.svc_proto(svc, ipv4);
	if (p == NULL && sc.svc_add_proto(svc, ipv4)) {
		p = sc.svc_proto(svc, ipv4);
	}
	if (p != NULL) {
		CFDictionaryRef cfg = sc.proto_get(p);
		CFTypeRef m = cfg != NULL ? sc.dget(cfg, method_key) : NULL;
		if (m == NULL || !sc.equal(m, dhcp)) {
			const void *k[] = { method_key }, *v[] = { dhcp };
			CFDictionaryRef d = sc.dcreate(NULL, k, v, 1, sc.dkeycb, sc.dvalcb);
			sc.proto_set(p, d);
			sc.proto_set_enabled(p, 1);
			changed = true;
			dprintf(console, "GUAMNA NET: en2 IPv4 was %s, now DHCP\n", C(m, a, sizeof(a)));
		}
	} else {
		dprintf(console, "GUAMNA NET: en2 has no IPv4 protocol: %s\n", sc_err());
	}
	if (changed) {
		bool ok = sc.prefs_commit(prefs) && sc.prefs_apply(prefs);
		dprintf(console, "GUAMNA NET: saved and applied: %s\n", ok ? "yes" : sc_err());
	} else {
		dprintf(console, "GUAMNA NET: en2 already has DHCP, nothing to change\n");
	}
	sc.prefs_unlock(prefs);
}

/* In a grandchild: the stand-in goes on to become its daemon at once. */
static void
net_setup_background(int console)
{
	pid_t pid = fork();
	if (pid == 0) {
		if (fork() == 0) {
			net_setup(console);
			_exit(0);
		}
		_exit(0);
	}
	if (pid > 0) {
		waitpid(pid, NULL, 0);
	}
}
