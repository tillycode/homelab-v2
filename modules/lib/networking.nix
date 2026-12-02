{ lib, ... }:
let
  pow2 = n: if n == 0 then 1 else 2 * pow2 (n - 1);

  base =
    final:
    let
      length = final.bits / final.baseBits;
      base = pow2 final.baseBits;
      assertSameFamily =
        other: lib.assertMsg (final.version == other.version) "Cannot operate on different IP families";
    in
    {
      family = {
        inherit (final)
          version
          family
          ;

        parse = address: final.newAddress (final.parse address);
        parseCidr =
          cidr:
          let
            parts = lib.splitString "/" cidr;
            address = final.parse (lib.elemAt parts 0);
            prefix = lib.toInt (lib.elemAt parts 1);
          in
          assert lib.assertMsg (
            builtins.length parts == 2 && prefix >= 0 && prefix <= final.bits
          ) "Invalid CIDR: ${cidr}";
          final.newCidr address prefix;
        mask =
          prefix:
          final.newAddress (
            assert lib.assertMsg (
              lib.isInt prefix && prefix >= 0 && prefix <= final.bits
            ) "prefix must be between 0 and ${toString final.bits}";
            lib.genList (
              i:
              if (i + 1) * final.baseBits <= prefix then
                base - 1
              else if i * final.baseBits >= prefix then
                0
              else
                base - pow2 ((i + 1) * final.baseBits - prefix)
            ) length
          );
      };

      address = {
        inherit (final)
          version
          family
          packed
          ;

        bitNot = final.newAddress (lib.map (lib.bitXor (base - 1)) final.packed);
        bitAnd =
          other:
          assert assertSameFamily other;
          final.newAddress (lib.zipListsWith lib.bitAnd final.packed other.packed);
        bitOr =
          other:
          assert assertSameFamily other;
          final.newAddress (lib.zipListsWith lib.bitOr final.packed other.packed);
        bitXor =
          other:
          assert assertSameFamily other;
          final.newAddress (lib.zipListsWith lib.bitXor final.packed other.packed);
        compare =
          other:
          assert assertSameFamily other;
          lib.compare final.packed other.packed;
        lessThan =
          other:
          assert assertSameFamily other;
          final.packed < other.packed;
        equals =
          other:
          assert assertSameFamily other;
          final.packed == other.packed;

        addInt =
          offset:
          let
            result =
              lib.foldr
                (
                  val: acc:
                  let
                    sum = val + acc.carry;
                  in
                  {
                    carry = lib.div sum base;
                    packed = [ (lib.mod sum base) ] ++ acc.packed;
                  }
                )
                {
                  carry = offset;
                  packed = [ ];
                }
                final.packed;
          in
          final.newAddress (
            assert lib.assertMsg (offset >= 0) "Offset must be non-negative";
            assert lib.assertMsg (result.carry == 0) "Address overflow";
            result.packed
          );

        __toString = self: self.compressed;
      };

      cidr = {
        inherit (final)
          version
          family
          packed
          prefix
          ;
        compressed = "${final.address.compressed}/${toString final.prefix}";
        exploded = "${final.address.exploded}/${toString final.prefix}";

        address = final.newAddress final.address.packed;
        networkAddress = final.address.bitAnd (final.family.mask final.prefix);

        __toString = self: self.compressed;
      };
    };

  mkFamily =
    overlay:
    let
      define = lib.extends overlay base;
      instantiate = fields: lib.fix (self: define self // fields // constructors);
      constructors = {
        newAddress = packed: (instantiate { inherit packed; }).address;
        newCidr = packed: prefix: (instantiate { inherit packed prefix; }).cidr;
      };
    in
    instantiate { };

  ipv4 = mkFamily (
    final: prev: {
      version = 4;
      bits = 32;
      baseBits = 8;

      parse =
        address:
        let
          packed = lib.map lib.toIntBase10 (lib.splitString "." address);
        in
        assert lib.assertMsg (
          lib.length packed == 4 && lib.all (x: x >= 0 && x <= 255) packed
        ) "${address} is not a valid IPv4 address";
        packed;

      address = prev.address // {
        exploded = lib.concatMapStringsSep "." (part: lib.toString part) final.packed;
        compressed = final.address.exploded;
      };
    }
  );

  ipv6 = mkFamily (
    final: prev: {
      version = 6;
      bits = 128;
      baseBits = 16;

      parse =
        address:
        lib.map lib.fromHexString (lib.splitString ":" (lib.network.ipv6.fromString address).address);

      address = prev.address // {
        exploded = lib.concatMapStringsSep ":" (
          part: lib.fixedWidthString 4 "0" (lib.toLower (lib.toHexString part))
        ) final.packed;
        compressed =
          let
            zeros =
              (lib.foldl
                (acc: val: rec {
                  start = if val == 0 && acc.len == 0 then acc.i else acc.start;
                  len = if val == 0 then acc.len + 1 else 0;
                  best = if len > acc.best.len then { inherit start len; } else acc.best;
                  i = acc.i + 1;
                })
                rec {
                  start = 0;
                  len = 0;
                  best = { inherit start len; };
                  i = 0;
                }
                final.packed
              ).best;

            format = lib.concatMapStringsSep ":" (part: lib.toLower (lib.toHexString part));
            prefix = format (lib.sublist 0 zeros.start final.packed);
            suffix = format (lib.sublist (zeros.start + zeros.len) (lib.length final.packed) final.packed);
          in
          if zeros.len > 1 then "${prefix}::${suffix}" else format final.packed;
      };
    }
  );

  isIpv6 = lib.hasInfix ":";
in
{
  flakeLib.networking = {
    ipv4 = ipv4.family;
    ipv6 = ipv6.family;
    parse = address: if isIpv6 address then ipv6.family.parse address else ipv4.family.parse address;
    parseCidr = cidr: if isIpv6 cidr then ipv6.family.parseCidr cidr else ipv4.family.parseCidr cidr;
  };
}
