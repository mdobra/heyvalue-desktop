/*
 * SPDX-FileCopyrightText: 2026 HeyValue
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

#pragma once

// HeyCloud hard server lock (BRANDING.md decision D3).
// When the build enforces APPLICATION_SERVER_URL (APPLICATION_SERVER_URL_ENFORCE), the client may only ever
// connect to that server: no runtime override (--overrideserverurl, overrideServerUrl config key) and no other
// URL in the setup wizard or in command-line account setup (--serverurl).

#include "config.h"

#include <QString>
#include <QUrl>

namespace OCC::ServerUrlLock
{

[[nodiscard]] inline bool isEnforced()
{
#if defined(APPLICATION_SERVER_URL) && defined(APPLICATION_SERVER_URL_ENFORCE)
    return true;
#else
    return false;
#endif
}

[[nodiscard]] inline QString enforcedServerUrl()
{
#if defined(APPLICATION_SERVER_URL) && defined(APPLICATION_SERVER_URL_ENFORCE)
    return QStringLiteral(APPLICATION_SERVER_URL);
#else
    return {};
#endif
}

// True when the build does not enforce a server, or when url points to the enforced server
// (same scheme, host and port; the path is not compared).
[[nodiscard]] inline bool isAllowed(const QUrl &url)
{
    if (!isEnforced()) {
        return true;
    }
    const QUrl enforced(enforcedServerUrl());
    const auto defaultPort = [](const QUrl &u) {
        return u.scheme().compare(QStringLiteral("http"), Qt::CaseInsensitive) == 0 ? 80 : 443;
    };
    return url.scheme().compare(enforced.scheme(), Qt::CaseInsensitive) == 0 && url.host().compare(enforced.host(), Qt::CaseInsensitive) == 0
        && url.port(defaultPort(url)) == enforced.port(defaultPort(enforced));
}

} // namespace OCC::ServerUrlLock
