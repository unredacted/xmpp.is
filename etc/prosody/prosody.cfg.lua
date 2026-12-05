network_backend = "epoll"
pidfile = "/var/run/prosody/prosody.pid"
-- /etc/prosody/modules holds patched copies of community modules (synced from this repo),
-- it must come before the prosody-modules checkout in /var/lib/prosody/modules
plugin_paths = { "/usr/lib/prosody/modules", "/etc/prosody/modules", "/var/lib/prosody/modules" }
c2s_ports = { "5222" }
c2s_direct_tls_ports = { "5223" }
s2s_ports = { "5269" }
s2s_direct_tls_ports = { "5270" }
default_storage = "sql"
authentication = "internal_hashed"

-- Global S2S security settings (moved from vhosts)
s2s_secure_auth = true
s2s_require_encryption = true
trusted_proxies = { "127.0.0.1" }

	-- mod_storage_sql --
	sql = {
		driver = "PostgreSQL";
		database = "prosody";
		username = "prosody";
		host = "127.0.0.1";
		--INSERT_DB_PASSWORD--
	}

	-- mod_reload_modules --

	reload_modules = {

	"tls";

	}

	modules_enabled = {

	-- Core Enabled Modules --

	"roster"; -- Allow users to have a roster. Recommended ;)
	"saslauth"; -- Authentication for clients and servers. Recommended if you want to log in.
	"sasl2"; -- Support for SASL2 https://modules.prosody.im/mod_sasl2.html
	"tls"; -- Add support for secure TLS on c2s/s2s connections
	"dialback"; -- s2s dialback support
	"disco"; -- Service discovery
	"private"; -- Private XML storage (for room bookmarks, etc.)
	"vcard4"; -- Add support for the new vcard format
	"vcard_legacy"; -- Support old vcard format for legacy clients
	"version"; -- Replies to server version requests
	"uptime"; -- Report how long server has been running
	"time"; -- Let others know the time here on this server
	"ping"; -- Replies to XMPP pings with pongs
	"pep"; -- Enables users to publish their mood, activity, playing music and more
	"register"; -- Allow users to register on this server using a client and change passwords
	"admin_adhoc"; -- Allows administration via an XMPP client that supports ad-hoc commands
	"announce"; -- Send announcement to all online users
	--"motd"; -- Message of the day: shown to users on login (fundraiser notice)
	"bosh"; -- Enable BOSH clients, aka "Jabber over HTTP"
    "admin_telnet"; -- Opens telnet console interface on localhost port 5582
	"admin_shell"; -- Opens a Prosody shell (prosodyctl shell)
	"welcome"; -- Welcome users who register accounts
	"blocklist"; -- New module replacing mod_privacy
	"carbons"; -- Officially included in Prosody now
	"watchregistrations"; -- Alert admins of registrations

	--- Downloaded & Enabled Modules ---

	-- Misc --

	"reload_modules";
	"default_vcard";
	"cloud_notify";
	"server_contact_info";
	"lastlog";
	"bookmarks";
	"turncredentials";
	--"prometheus";
	"password_reset";
	"web_password_reset";
	"web_account_delete";

	-- Security --

	"block_registrations";
	"limits";
	"limit_auth";
	"firewall";
	"sasl_ssdp";
	"sasl2_bind2";
	--"anti_spam"; # Doesn't seem to work with Prosody 0.13.0

	-- Optimzation --

	"smacks";
	"csi";
	"csi_simple"; -- Replaces csi_battery_saver, throttle_presence & filter_chatstates, which don't support being combined
	"log_slow_events";
	"mam";
	"presence_cache";
	"presence_dedup";
	};

	modules_disabled = {

	-- Disabled Modules --

	"groups"; -- Shared roster support
	"legacyauth"; -- Legacy authentication. Only used by some old clients and bots.
	};

	-- mod_welcome --

	welcome_message = "Welcome to $host, make sure you browse around the site for more details about us! https://xmpp.is/"

	-- mod_motd --
	-- TEMPORARY fundraiser notice for the Tor internet freedom funding round
	-- (ends 2026-06-19). Remove this block AND re-disable mod_motd
	-- (move "motd" back into modules_disabled) once the round closes.
	-- motd_jid is intentionally left unset so each VirtualHost sends from its own domain.
	motd_text = [[
XMPP.is is run by Unredacted, a nonprofit. Donations keep this server, our Tor relays, bridges, and proxies online, and we need them to keep operating.

The Tor Project is running a matching round for internet freedom until June 19, so even a small donation has extra impact right now. Please give what you can: https://internetfreedom.torproject.org/projects/unredacted/

Questions, or want to meet the community? Join the lounge at lounge@muc.xmpp.is. We're on other platforms too: https://unredacted.org/contact/]]

	-- mod_watchregistrations --

	registration_watchers = { "admin@xmpp.is" } -- mod_watchregistrations will use this list of users instead of the admin list
	registration_notification = "User $username just registered on $host"

	-- mod_server_contact_info --

	contact_info = {
	abuse = { "https://xmpp.is/contact/" };
	admin = { "https://xmpp.is/contact/" };
	feedback = { "https://xmpp.is/contact/" };
	support = { "mailto:support@xmpp.is" };
	};

	-- Log Config --

	log = {
	info = "/var/log/prosody/prosody.info";
	warn = "/var/log/prosody/prosody.warn";
	error = "/var/log/prosody/prosody.err";
	debug = "/dev/null";
	}

	-- mod_tls --

	ssl = {
		certificate = "/etc/prosody/certs/xmpp.is.crt";
		key = "/etc/prosody/certs/xmpp.is.key";
		-- Hybrid post-quantum key exchange first. Prosody's built-in default list is
		-- { "X25519", "P-384", "P-256", "P-521" }, which overrides OpenSSL's defaults and
		-- leaves ML-KEM out. Needs OpenSSL >= 3.5 (Debian 13). Applies to every listener
		-- (c2s, s2s, direct TLS, onion vhost) because per-host ssl blocks only set cert/key.
		-- P-256 is left out on purpose: the NSA's December 2026 advisory asks for P-384 or
		-- stronger as the classical fallback and for weaker curves to be removed from
		-- key-exchange preferences. Clients and servers that offer P-256 virtually always offer P-384 too.
		curveslist = { "X25519MLKEM768", "X25519", "P-384", "P-521" };
	}

	https_ssl = {
		certificate = "/etc/prosody/certs/xmpp.is.crt";
		key = "/etc/prosody/certs/xmpp.is.key";
	}

	c2s_direct_tls_ssl = {
		certificate = "/etc/prosody/certs/xmpp.is.crt";
		key = "/etc/prosody/certs/xmpp.is.key";
	}

	s2s_direct_tls_ssl = {
		certificate = "/etc/prosody/certs/xmpp.is.crt";
		key = "/etc/prosody/certs/xmpp.is.key";
	}

	-- mod_firewall --
	firewall_scripts = {
		"/etc/prosody/firewall/admin-whitelist.pfw";
		"module:scripts/spam-blocking.pfw";
		"module:scripts/spam-blocklists.pfw";
	}

	-- mod_anti_spam --
	--anti_spam_services = { "xmppbl.org" } # Doesn't seem to work with Prosody 0.13.0

	-- mod_limits --

	limits = {

	c2s = {
	rate = "500kb/s";
	burst = "30s";
	};

	s2sin = {
	rate = "1000kb/s";
	burst = "30s";
	};

	s2sout = {
	rate = "1000kb/s";
	burst = "30s";
	};

	}

-- Stanza size limits --
-- Raised from Prosody's defaults (256 KiB c2s, 512 KiB s2s) so post-quantum
-- OMEMO bundles fit: a urn:monocles:omemo-pq:1 bundle with 100 ML-KEM-1024
-- prekeys is ~232 KB in a single PEP publish, and going over the limit
-- closes the client's stream.
c2s_stanza_size_limit = 512 * 1024
s2s_stanza_size_limit = 1024 * 1024

-- mod_http --

http_default_host = "http.xmpp.is"

http_ports = { 5280 }
http_interfaces = { "0.0.0.0", "::" }

https_ports = { 5281 }
https_interfaces = { "*", "::" }

-- mod_bosh --
consider_bosh_secure = true

-- mod_log_slow_events --
log_slow_events_threshold = 1

-- Lua garbage collector --
-- Prosody is single-threaded and every GC cycle ends with a 3-4 second pause on our ~800 MiB
-- Lua heap. With the default threshold (105) a new cycle starts after only 5% heap growth,
-- which meant a full-server freeze every 9-25 seconds depending on load. 150 waits for 50%
-- growth instead (about 10x fewer cycles) at the cost of a larger peak heap (~1.2 GiB).
-- Only applied on restart, not on reload.
gc = {
	mode = "incremental";
	threshold = 150;
	speed = 500;
}

-- mod_limit_auth --
limit_auth_period = 30
limit_auth_max = 5

-- mod_mam --
default_archive_policy = false
archive_expires_after = "90d"
max_archive_query_results = 50
archive_store = "archive2"
mam_smart_enable = true

-- mod_smacks --
smacks_hibernation_time = 600
smacks_enabled_s2s = false
smacks_s2s_resend = false
smacks_max_unacked_stanzas = 5
smacks_max_ack_delay = 30
smacks_max_hibernated_sessions = 10
smacks_max_old_sessions = 10

-- mod_pep --
pep_max_items = 32
pep_service_cache_size = 1000
pep_info_cache_size = 1000

-- mod_block_registrations --
block_registrations_users = { "administrator", "admin", "hostmaster", "postmaster", "webmaster", "root", "xmpp", "lunar" }
block_registrations_require = "^[a-zA-Z0-9_.-]+$" -- Allow only simple ASCII characters in usernames

-- mod_turncredentials --
turncredentials_host = "turn.xmpp.is"
-- turncredentials_secret inserted with prosody-secrets.sh script --

-- mod_prometheus --
--statistics = "internal"
--statistics_interval = manual

Include "conf.d/*.cfg.lua"

--INSERT_SECRETS--
