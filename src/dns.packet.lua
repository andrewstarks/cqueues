local loader = function(loader, ...)
	local packet = require"_cqueues.dns.packet"
	local record = require"_cqueues.dns.record" -- dns.record depends on dns.packet

	local function toconst(id, map, what, lvl)
		local n

		if id == nil then
			return
		elseif type(id) == "number" then
			n = map[id] and id
		elseif type(id) == "string" then
			n = map[id] or map[string.upper(id)]
		end

		if not n then
			error((tostring(id) .. ": unknown DNS " .. what), lvl + 1)
		end

		return n
	end -- toconst


	-- The high bit of the class field carries the mDNS cache-flush bit in
	-- responses (RFC 6762 §10.2) and the unicast-response (QU) bit in
	-- questions (§5.4). toconst() only knows the base classes, so additionally
	-- accept a numeric class with the bit already set, or a table of the form
	-- { "IN", flush = true } / { class = "IN", unicast = true }. Arithmetic
	-- rather than bitwise ops keeps this loadable on Lua 5.1/5.2.
	local CLASS_TOPBIT = 0x8000

	local function toclass(class, lvl)
		if type(class) == "table" then
			local base = toconst(class.class or class[1] or "IN", record.class, "class", lvl + 1)

			if class.flush or class.unicast then
				return base + CLASS_TOPBIT
			end

			return base
		elseif type(class) == "number" and class >= CLASS_TOPBIT then
			return toconst(class - CLASS_TOPBIT, record.class, "class", lvl + 1) + CLASS_TOPBIT
		end

		return toconst(class, record.class, "class", lvl + 1)
	end -- toclass


	local _push; _push = packet.interpose("push", function (self, section, name, type, class, ttl, rdata)
		section = toconst(section, packet.section, "section", 2)
		class = toclass(class, 2)

		if record.type[type] then
			type = toconst(type, record.type, "type", 2)
		else
			-- An rrtype cqueues does not model: accept its numeric wire
			-- code (the rdata is then taken as raw RDATA bytes); reject an
			-- unrecognized name as before.
			type = tonumber(type) or toconst(type, record.type, "type", 2)
		end

		return _push(self, section, name, type, class, ttl, rdata)
	end) -- packet:push


	--
	-- TODO: Don't restrict ourselves to the C iteration interface,
	-- which is limited by fixed-sized fields. For example, you cannot
	-- specify multiple different record types because the type
	-- identifiers cannot be ORd together.
	--
	local _grep; _grep = packet.interpose("grep", function (self, opts)
		if opts then
			opts.type = toconst(opts.type, record.type, "type", 2)
			opts.class = toconst(opts.class, record.class, "class", 2)

			if type(opts.section) == "string" then
				local n = 0

				for s in string.gmatch(opts.section, "%a+") do
					n = n + toconst(s, packet.section, "section", 2)
				end

				opts.section = n
			elseif type(opts.section) == "table" then
				local n = 0

				for i=1,#opts.section do
					n = n + toconst(opts.section[i], packet.section, "section", 2)
				end

				opts.section = n
			end
		end

		return _grep(self, opts)
	end) -- packet:grep


	return packet
end

return loader(loader, ...)
