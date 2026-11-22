// Generated from schema/jsx.entities.tsv; do not edit.
// Entity facts derived from Yuku under MIT; see third_party/jsx_entities/LICENSE.

///|
/// Number of supported XHTML JSX entity names, including apos.
pub const JSX_ENTITY_COUNT : Int32 = 253

///|
/// Match a case-sensitive entity name without creating a String.
fn jsx_entity_name(bytes : BytesView) -> UInt32? {
  match bytes.length() {
    2 =>
      match bytes[0] {
        b'M' => {
          if bytes == b"Mu" {
            return Some(924U)
          }
          None
        }
        b'N' => {
          if bytes == b"Nu" {
            return Some(925U)
          }
          None
        }
        b'P' => {
          if bytes == b"Pi" {
            return Some(928U)
          }
          None
        }
        b'X' => {
          if bytes == b"Xi" {
            return Some(926U)
          }
          None
        }
        b'g' => {
          if bytes == b"ge" {
            return Some(8805U)
          }
          if bytes == b"gt" {
            return Some(62U)
          }
          None
        }
        b'l' => {
          if bytes == b"le" {
            return Some(8804U)
          }
          if bytes == b"lt" {
            return Some(60U)
          }
          None
        }
        b'm' => {
          if bytes == b"mu" {
            return Some(956U)
          }
          None
        }
        b'n' => {
          if bytes == b"ne" {
            return Some(8800U)
          }
          if bytes == b"ni" {
            return Some(8715U)
          }
          if bytes == b"nu" {
            return Some(957U)
          }
          None
        }
        b'o' => {
          if bytes == b"or" {
            return Some(8744U)
          }
          None
        }
        b'p' => {
          if bytes == b"pi" {
            return Some(960U)
          }
          None
        }
        b'x' => {
          if bytes == b"xi" {
            return Some(958U)
          }
          None
        }
        _ => None
      }
    3 =>
      match bytes[0] {
        b'C' => {
          if bytes == b"Chi" {
            return Some(935U)
          }
          None
        }
        b'E' => {
          if bytes == b"Eta" {
            return Some(919U)
          }
          if bytes == b"ETH" {
            return Some(208U)
          }
          None
        }
        b'P' => {
          if bytes == b"Phi" {
            return Some(934U)
          }
          if bytes == b"Psi" {
            return Some(936U)
          }
          None
        }
        b'R' => {
          if bytes == b"Rho" {
            return Some(929U)
          }
          None
        }
        b'T' => {
          if bytes == b"Tau" {
            return Some(932U)
          }
          None
        }
        b'a' => {
          if bytes == b"amp" {
            return Some(38U)
          }
          if bytes == b"and" {
            return Some(8743U)
          }
          if bytes == b"ang" {
            return Some(8736U)
          }
          None
        }
        b'c' => {
          if bytes == b"cap" {
            return Some(8745U)
          }
          if bytes == b"chi" {
            return Some(967U)
          }
          if bytes == b"cup" {
            return Some(8746U)
          }
          None
        }
        b'd' => {
          if bytes == b"deg" {
            return Some(176U)
          }
          None
        }
        b'e' => {
          if bytes == b"eta" {
            return Some(951U)
          }
          if bytes == b"eth" {
            return Some(240U)
          }
          None
        }
        b'i' => {
          if bytes == b"int" {
            return Some(8747U)
          }
          None
        }
        b'l' => {
          if bytes == b"loz" {
            return Some(9674U)
          }
          if bytes == b"lrm" {
            return Some(8206U)
          }
          None
        }
        b'n' => {
          if bytes == b"not" {
            return Some(172U)
          }
          None
        }
        b'p' => {
          if bytes == b"phi" {
            return Some(966U)
          }
          if bytes == b"piv" {
            return Some(982U)
          }
          if bytes == b"psi" {
            return Some(968U)
          }
          None
        }
        b'r' => {
          if bytes == b"reg" {
            return Some(174U)
          }
          if bytes == b"rho" {
            return Some(961U)
          }
          if bytes == b"rlm" {
            return Some(8207U)
          }
          None
        }
        b's' => {
          if bytes == b"shy" {
            return Some(173U)
          }
          if bytes == b"sim" {
            return Some(8764U)
          }
          if bytes == b"sub" {
            return Some(8834U)
          }
          if bytes == b"sum" {
            return Some(8721U)
          }
          if bytes == b"sup" {
            return Some(8835U)
          }
          None
        }
        b't' => {
          if bytes == b"tau" {
            return Some(964U)
          }
          None
        }
        b'u' => {
          if bytes == b"uml" {
            return Some(168U)
          }
          None
        }
        b'y' => {
          if bytes == b"yen" {
            return Some(165U)
          }
          None
        }
        b'z' => {
          if bytes == b"zwj" {
            return Some(8205U)
          }
          None
        }
        _ => None
      }
    4 =>
      match bytes[0] {
        b'A' => {
          if bytes == b"Auml" {
            return Some(196U)
          }
          None
        }
        b'B' => {
          if bytes == b"Beta" {
            return Some(914U)
          }
          None
        }
        b'E' => {
          if bytes == b"Euml" {
            return Some(203U)
          }
          None
        }
        b'I' => {
          if bytes == b"Iota" {
            return Some(921U)
          }
          if bytes == b"Iuml" {
            return Some(207U)
          }
          None
        }
        b'O' => {
          if bytes == b"Ouml" {
            return Some(214U)
          }
          None
        }
        b'U' => {
          if bytes == b"Uuml" {
            return Some(220U)
          }
          None
        }
        b'Y' => {
          if bytes == b"Yuml" {
            return Some(376U)
          }
          None
        }
        b'Z' => {
          if bytes == b"Zeta" {
            return Some(918U)
          }
          None
        }
        b'a' => {
          if bytes == b"apos" {
            return Some(39U)
          }
          if bytes == b"auml" {
            return Some(228U)
          }
          None
        }
        b'b' => {
          if bytes == b"beta" {
            return Some(946U)
          }
          if bytes == b"bull" {
            return Some(8226U)
          }
          None
        }
        b'c' => {
          if bytes == b"cent" {
            return Some(162U)
          }
          if bytes == b"circ" {
            return Some(710U)
          }
          if bytes == b"cong" {
            return Some(8773U)
          }
          if bytes == b"copy" {
            return Some(169U)
          }
          None
        }
        b'd' => {
          if bytes == b"darr" {
            return Some(8595U)
          }
          if bytes == b"dArr" {
            return Some(8659U)
          }
          None
        }
        b'e' => {
          if bytes == b"emsp" {
            return Some(8195U)
          }
          if bytes == b"ensp" {
            return Some(8194U)
          }
          if bytes == b"euml" {
            return Some(235U)
          }
          if bytes == b"euro" {
            return Some(8364U)
          }
          None
        }
        b'f' => {
          if bytes == b"fnof" {
            return Some(402U)
          }
          None
        }
        b'h' => {
          if bytes == b"harr" {
            return Some(8596U)
          }
          if bytes == b"hArr" {
            return Some(8660U)
          }
          None
        }
        b'i' => {
          if bytes == b"iota" {
            return Some(953U)
          }
          if bytes == b"isin" {
            return Some(8712U)
          }
          if bytes == b"iuml" {
            return Some(239U)
          }
          None
        }
        b'l' => {
          if bytes == b"lang" {
            return Some(9001U)
          }
          if bytes == b"larr" {
            return Some(8592U)
          }
          if bytes == b"lArr" {
            return Some(8656U)
          }
          None
        }
        b'm' => {
          if bytes == b"macr" {
            return Some(175U)
          }
          None
        }
        b'n' => {
          if bytes == b"nbsp" {
            return Some(160U)
          }
          if bytes == b"nsub" {
            return Some(8836U)
          }
          None
        }
        b'o' => {
          if bytes == b"ordf" {
            return Some(170U)
          }
          if bytes == b"ordm" {
            return Some(186U)
          }
          if bytes == b"ouml" {
            return Some(246U)
          }
          None
        }
        b'p' => {
          if bytes == b"para" {
            return Some(182U)
          }
          if bytes == b"part" {
            return Some(8706U)
          }
          if bytes == b"perp" {
            return Some(8869U)
          }
          if bytes == b"prod" {
            return Some(8719U)
          }
          if bytes == b"prop" {
            return Some(8733U)
          }
          None
        }
        b'q' => {
          if bytes == b"quot" {
            return Some(34U)
          }
          None
        }
        b'r' => {
          if bytes == b"rang" {
            return Some(9002U)
          }
          if bytes == b"rarr" {
            return Some(8594U)
          }
          if bytes == b"rArr" {
            return Some(8658U)
          }
          if bytes == b"real" {
            return Some(8476U)
          }
          None
        }
        b's' => {
          if bytes == b"sdot" {
            return Some(8901U)
          }
          if bytes == b"sect" {
            return Some(167U)
          }
          if bytes == b"sube" {
            return Some(8838U)
          }
          if bytes == b"sup1" {
            return Some(185U)
          }
          if bytes == b"sup2" {
            return Some(178U)
          }
          if bytes == b"sup3" {
            return Some(179U)
          }
          if bytes == b"supe" {
            return Some(8839U)
          }
          None
        }
        b'u' => {
          if bytes == b"uarr" {
            return Some(8593U)
          }
          if bytes == b"uArr" {
            return Some(8657U)
          }
          if bytes == b"uuml" {
            return Some(252U)
          }
          None
        }
        b'y' => {
          if bytes == b"yuml" {
            return Some(255U)
          }
          None
        }
        b'z' => {
          if bytes == b"zeta" {
            return Some(950U)
          }
          if bytes == b"zwnj" {
            return Some(8204U)
          }
          None
        }
        _ => None
      }
    5 =>
      match bytes[0] {
        b'A' => {
          if bytes == b"Acirc" {
            return Some(194U)
          }
          if bytes == b"AElig" {
            return Some(198U)
          }
          if bytes == b"Alpha" {
            return Some(913U)
          }
          if bytes == b"Aring" {
            return Some(197U)
          }
          None
        }
        b'D' => {
          if bytes == b"Delta" {
            return Some(916U)
          }
          None
        }
        b'E' => {
          if bytes == b"Ecirc" {
            return Some(202U)
          }
          None
        }
        b'G' => {
          if bytes == b"Gamma" {
            return Some(915U)
          }
          None
        }
        b'I' => {
          if bytes == b"Icirc" {
            return Some(206U)
          }
          None
        }
        b'K' => {
          if bytes == b"Kappa" {
            return Some(922U)
          }
          None
        }
        b'O' => {
          if bytes == b"Ocirc" {
            return Some(212U)
          }
          if bytes == b"OElig" {
            return Some(338U)
          }
          if bytes == b"Omega" {
            return Some(937U)
          }
          None
        }
        b'P' => {
          if bytes == b"Prime" {
            return Some(8243U)
          }
          None
        }
        b'S' => {
          if bytes == b"Sigma" {
            return Some(931U)
          }
          None
        }
        b'T' => {
          if bytes == b"Theta" {
            return Some(920U)
          }
          if bytes == b"THORN" {
            return Some(222U)
          }
          None
        }
        b'U' => {
          if bytes == b"Ucirc" {
            return Some(219U)
          }
          None
        }
        b'a' => {
          if bytes == b"acirc" {
            return Some(226U)
          }
          if bytes == b"acute" {
            return Some(180U)
          }
          if bytes == b"aelig" {
            return Some(230U)
          }
          if bytes == b"alpha" {
            return Some(945U)
          }
          if bytes == b"aring" {
            return Some(229U)
          }
          if bytes == b"asymp" {
            return Some(8776U)
          }
          None
        }
        b'b' => {
          if bytes == b"bdquo" {
            return Some(8222U)
          }
          None
        }
        b'c' => {
          if bytes == b"cedil" {
            return Some(184U)
          }
          if bytes == b"clubs" {
            return Some(9827U)
          }
          if bytes == b"crarr" {
            return Some(8629U)
          }
          None
        }
        b'd' => {
          if bytes == b"delta" {
            return Some(948U)
          }
          if bytes == b"diams" {
            return Some(9830U)
          }
          None
        }
        b'e' => {
          if bytes == b"ecirc" {
            return Some(234U)
          }
          if bytes == b"empty" {
            return Some(8709U)
          }
          if bytes == b"equiv" {
            return Some(8801U)
          }
          if bytes == b"exist" {
            return Some(8707U)
          }
          None
        }
        b'f' => {
          if bytes == b"frasl" {
            return Some(8260U)
          }
          None
        }
        b'g' => {
          if bytes == b"gamma" {
            return Some(947U)
          }
          None
        }
        b'i' => {
          if bytes == b"icirc" {
            return Some(238U)
          }
          if bytes == b"iexcl" {
            return Some(161U)
          }
          if bytes == b"image" {
            return Some(8465U)
          }
          if bytes == b"infin" {
            return Some(8734U)
          }
          None
        }
        b'k' => {
          if bytes == b"kappa" {
            return Some(954U)
          }
          None
        }
        b'l' => {
          if bytes == b"laquo" {
            return Some(171U)
          }
          if bytes == b"lceil" {
            return Some(8968U)
          }
          if bytes == b"ldquo" {
            return Some(8220U)
          }
          if bytes == b"lsquo" {
            return Some(8216U)
          }
          None
        }
        b'm' => {
          if bytes == b"mdash" {
            return Some(8212U)
          }
          if bytes == b"micro" {
            return Some(181U)
          }
          if bytes == b"minus" {
            return Some(8722U)
          }
          None
        }
        b'n' => {
          if bytes == b"nabla" {
            return Some(8711U)
          }
          if bytes == b"ndash" {
            return Some(8211U)
          }
          if bytes == b"notin" {
            return Some(8713U)
          }
          None
        }
        b'o' => {
          if bytes == b"ocirc" {
            return Some(244U)
          }
          if bytes == b"oelig" {
            return Some(339U)
          }
          if bytes == b"oline" {
            return Some(8254U)
          }
          if bytes == b"omega" {
            return Some(969U)
          }
          if bytes == b"oplus" {
            return Some(8853U)
          }
          None
        }
        b'p' => {
          if bytes == b"pound" {
            return Some(163U)
          }
          if bytes == b"prime" {
            return Some(8242U)
          }
          None
        }
        b'r' => {
          if bytes == b"radic" {
            return Some(8730U)
          }
          if bytes == b"raquo" {
            return Some(187U)
          }
          if bytes == b"rceil" {
            return Some(8969U)
          }
          if bytes == b"rdquo" {
            return Some(8221U)
          }
          if bytes == b"rsquo" {
            return Some(8217U)
          }
          None
        }
        b's' => {
          if bytes == b"sbquo" {
            return Some(8218U)
          }
          if bytes == b"sigma" {
            return Some(963U)
          }
          if bytes == b"szlig" {
            return Some(223U)
          }
          None
        }
        b't' => {
          if bytes == b"theta" {
            return Some(952U)
          }
          if bytes == b"thorn" {
            return Some(254U)
          }
          if bytes == b"tilde" {
            return Some(732U)
          }
          if bytes == b"times" {
            return Some(215U)
          }
          if bytes == b"trade" {
            return Some(8482U)
          }
          None
        }
        b'u' => {
          if bytes == b"ucirc" {
            return Some(251U)
          }
          if bytes == b"upsih" {
            return Some(978U)
          }
          None
        }
        _ => None
      }
    6 =>
      match bytes[0] {
        b'A' => {
          if bytes == b"Aacute" {
            return Some(193U)
          }
          if bytes == b"Agrave" {
            return Some(192U)
          }
          if bytes == b"Atilde" {
            return Some(195U)
          }
          None
        }
        b'C' => {
          if bytes == b"Ccedil" {
            return Some(199U)
          }
          None
        }
        b'D' => {
          if bytes == b"Dagger" {
            return Some(8225U)
          }
          None
        }
        b'E' => {
          if bytes == b"Eacute" {
            return Some(201U)
          }
          if bytes == b"Egrave" {
            return Some(200U)
          }
          None
        }
        b'I' => {
          if bytes == b"Iacute" {
            return Some(205U)
          }
          if bytes == b"Igrave" {
            return Some(204U)
          }
          None
        }
        b'L' => {
          if bytes == b"Lambda" {
            return Some(923U)
          }
          None
        }
        b'N' => {
          if bytes == b"Ntilde" {
            return Some(209U)
          }
          None
        }
        b'O' => {
          if bytes == b"Oacute" {
            return Some(211U)
          }
          if bytes == b"Ograve" {
            return Some(210U)
          }
          if bytes == b"Oslash" {
            return Some(216U)
          }
          if bytes == b"Otilde" {
            return Some(213U)
          }
          None
        }
        b'S' => {
          if bytes == b"Scaron" {
            return Some(352U)
          }
          None
        }
        b'U' => {
          if bytes == b"Uacute" {
            return Some(218U)
          }
          if bytes == b"Ugrave" {
            return Some(217U)
          }
          None
        }
        b'Y' => {
          if bytes == b"Yacute" {
            return Some(221U)
          }
          None
        }
        b'a' => {
          if bytes == b"aacute" {
            return Some(225U)
          }
          if bytes == b"agrave" {
            return Some(224U)
          }
          if bytes == b"atilde" {
            return Some(227U)
          }
          None
        }
        b'b' => {
          if bytes == b"brvbar" {
            return Some(166U)
          }
          None
        }
        b'c' => {
          if bytes == b"ccedil" {
            return Some(231U)
          }
          if bytes == b"curren" {
            return Some(164U)
          }
          None
        }
        b'd' => {
          if bytes == b"dagger" {
            return Some(8224U)
          }
          if bytes == b"divide" {
            return Some(247U)
          }
          None
        }
        b'e' => {
          if bytes == b"eacute" {
            return Some(233U)
          }
          if bytes == b"egrave" {
            return Some(232U)
          }
          None
        }
        b'f' => {
          if bytes == b"forall" {
            return Some(8704U)
          }
          if bytes == b"frac12" {
            return Some(189U)
          }
          if bytes == b"frac14" {
            return Some(188U)
          }
          if bytes == b"frac34" {
            return Some(190U)
          }
          None
        }
        b'h' => {
          if bytes == b"hearts" {
            return Some(9829U)
          }
          if bytes == b"hellip" {
            return Some(8230U)
          }
          None
        }
        b'i' => {
          if bytes == b"iacute" {
            return Some(237U)
          }
          if bytes == b"igrave" {
            return Some(236U)
          }
          if bytes == b"iquest" {
            return Some(191U)
          }
          None
        }
        b'l' => {
          if bytes == b"lambda" {
            return Some(955U)
          }
          if bytes == b"lfloor" {
            return Some(8970U)
          }
          if bytes == b"lowast" {
            return Some(8727U)
          }
          if bytes == b"lsaquo" {
            return Some(8249U)
          }
          None
        }
        b'm' => {
          if bytes == b"middot" {
            return Some(183U)
          }
          None
        }
        b'n' => {
          if bytes == b"ntilde" {
            return Some(241U)
          }
          None
        }
        b'o' => {
          if bytes == b"oacute" {
            return Some(243U)
          }
          if bytes == b"ograve" {
            return Some(242U)
          }
          if bytes == b"oslash" {
            return Some(248U)
          }
          if bytes == b"otilde" {
            return Some(245U)
          }
          if bytes == b"otimes" {
            return Some(8855U)
          }
          None
        }
        b'p' => {
          if bytes == b"permil" {
            return Some(8240U)
          }
          if bytes == b"plusmn" {
            return Some(177U)
          }
          None
        }
        b'r' => {
          if bytes == b"rfloor" {
            return Some(8971U)
          }
          if bytes == b"rsaquo" {
            return Some(8250U)
          }
          None
        }
        b's' => {
          if bytes == b"scaron" {
            return Some(353U)
          }
          if bytes == b"sigmaf" {
            return Some(962U)
          }
          if bytes == b"spades" {
            return Some(9824U)
          }
          None
        }
        b't' => {
          if bytes == b"there4" {
            return Some(8756U)
          }
          if bytes == b"thinsp" {
            return Some(8201U)
          }
          None
        }
        b'u' => {
          if bytes == b"uacute" {
            return Some(250U)
          }
          if bytes == b"ugrave" {
            return Some(249U)
          }
          None
        }
        b'w' => {
          if bytes == b"weierp" {
            return Some(8472U)
          }
          None
        }
        b'y' => {
          if bytes == b"yacute" {
            return Some(253U)
          }
          None
        }
        _ => None
      }
    7 =>
      match bytes[0] {
        b'E' => {
          if bytes == b"Epsilon" {
            return Some(917U)
          }
          None
        }
        b'O' => {
          if bytes == b"Omicron" {
            return Some(927U)
          }
          None
        }
        b'U' => {
          if bytes == b"Upsilon" {
            return Some(933U)
          }
          None
        }
        b'a' => {
          if bytes == b"alefsym" {
            return Some(8501U)
          }
          None
        }
        b'e' => {
          if bytes == b"epsilon" {
            return Some(949U)
          }
          None
        }
        b'o' => {
          if bytes == b"omicron" {
            return Some(959U)
          }
          None
        }
        b'u' => {
          if bytes == b"upsilon" {
            return Some(965U)
          }
          None
        }
        _ => None
      }
    8 =>
      match bytes[0] {
        b't' => {
          if bytes == b"thetasym" {
            return Some(977U)
          }
          None
        }
        _ => None
      }
    _ => None
  }
}
