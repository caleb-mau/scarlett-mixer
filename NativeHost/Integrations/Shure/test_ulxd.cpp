#ifdef NDEBUG
#undef NDEBUG
#endif
#include "UlxdProtocol.hpp"
#include <cassert>
#include <iostream>
#include <string>
using namespace mixspan::integrations::shure;

int main() {
  assert(identityQuery() == "< GET MODEL >");
  UlxdFrameParser parser;
  assert(parser.feed("< REP MO").empty());
  const auto first = parser.feed("DEL {ULXD4Q} >");
  assert(first.size() == 1);
  assert(first[0].parameter == "MODEL");
  assert(first[0].value == "ULXD4Q");
  assert(!first[0].channel.has_value());

  const auto multiple = parser.feed("< REP 1 CHAN_NAME {Pastor} >\r\n"
                                    "< REP 2 CHAN_NAME {Worship} >");
  assert(multiple.size() == 2);
  assert(multiple[0].channel.value() == 1);
  assert(multiple[0].value == "Pastor");
  assert(multiple[1].channel.value() == 2);
  assert(multiple[1].value == "Worship");
  assert(parser.feed("< SET 1 MUTE ON >").empty());
  assert(parser.feed("< REP 7 MODEL {ULXD} >").empty());
  assert(parser.feed("< REP MODEL {bad\nbinary} >").empty());

  // Invalid or oversized input cannot grow parser memory unboundedly.
  assert(parser.feed(std::string(5000,'x')).empty());
  const auto clean = parser.feed("< REP MODEL {ULXD4D} >");
  assert(clean.size() == 1 && clean[0].value == "ULXD4D");
  std::cout << "MIXSPAN_SHURE_ULXD_READ_ONLY_PARSER_OK\n";
}
