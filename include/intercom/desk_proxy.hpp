#pragma once

#include <cctype>
#include <string>
#include <string_view>

namespace intercom {

// A catalog id Arbiter will accept in a path: letters, digits, '_' and '-'.
inline bool desk_agent_id_syntax(std::string_view id) {
  if (id.empty() || id.size() > 64) return false;
  for (unsigned char c : id) {
    if (!std::isalnum(c) && c != '_' && c != '-') return false;
  }
  return true;
}

inline bool desk_agent_id_reserved(std::string_view id) {
  auto same = [](std::string_view a, std::string_view b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) {
      const auto ca = static_cast<unsigned char>(a[i]);
      const auto cb = static_cast<unsigned char>(b[i]);
      if (std::tolower(ca) != std::tolower(cb)) return false;
    }
    return true;
  };
  return same(id, "arthur") || same(id, "index");
}

// Arthur and the built-in master are not specialists the desk may replace.
inline bool desk_subagent_writable(std::string_view id) {
  return desk_agent_id_syntax(id) && !desk_agent_id_reserved(id);
}

// The desk may read and change memory, schedules, todos, and specialist
// agents. The model catalogue is read-only, for the specialist picker.
// Nothing else on Arbiter is reachable through the device token.
inline bool desk_proxy_allowed(std::string_view method, std::string_view path) {
  const auto query = path.find('?');
  const auto bare = path.substr(0, query);
  if (bare.empty() || bare.front() != '/') return false;
  if (bare.find("..") != std::string_view::npos) return false;

  auto digits_after = [&](std::string_view prefix) {
    if (bare.size() <= prefix.size() || bare.compare(0, prefix.size(), prefix) != 0) {
      return false;
    }
    const auto rest = bare.substr(prefix.size());
    if (rest.empty()) return false;
    for (unsigned char c : rest) {
      if (!std::isdigit(c)) return false;
    }
    return true;
  };

  auto agent_id_after = [&](std::string_view prefix, std::string_view* id) {
    if (bare.size() <= prefix.size() || bare.compare(0, prefix.size(), prefix) != 0) {
      return false;
    }
    const auto rest = bare.substr(prefix.size());
    if (!desk_agent_id_syntax(rest)) return false;
    if (id) *id = rest;
    return true;
  };

  if (method == "GET" && (bare == "/v1/memory/entries" || bare == "/v1/schedules" ||
                          bare == "/v1/todos" || bare == "/v1/agents" ||
                          bare == "/v1/models")) {
    return true;
  }
  if (method == "POST" &&
      (bare == "/v1/memory/entries" || bare == "/v1/schedules" || bare == "/v1/agents")) {
    return true;
  }
  if (method == "PATCH" &&
      (digits_after("/v1/memory/entries/") || digits_after("/v1/schedules/") ||
       digits_after("/v1/todos/"))) {
    return true;
  }
  if (method == "DELETE" && digits_after("/v1/memory/entries/")) return true;

  std::string_view agent_id;
  if (agent_id_after("/v1/agents/", &agent_id)) {
    if (method == "GET") return true;
    if ((method == "PATCH" || method == "DELETE") && desk_subagent_writable(agent_id)) {
      return true;
    }
  }
  return false;
}

}  // namespace intercom
