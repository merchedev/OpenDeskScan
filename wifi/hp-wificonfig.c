/*
 * hp-wificonfig — configuración WiFi por USB para impresoras HP.
 *
 * Implementa el protocolo USB XML que HPLIP usa para los modelos con
 * wifi-config=1 (por ejemplo, HP DeskJet F4500/F4580). Reutiliza el
 * transporte hpmud y libusb del proyecto.
 *
 * No guarda credenciales. La contraseña se lee de stdin o de la terminal
 * y no se escribe en la salida.
 *
 * Licencia: GPL-2.0-or-later, igual que el resto del proyecto.
 */
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <getopt.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

#include "hpmud.h"

#define MAX_DEVICES 16
#define MAX_NETWORKS 64
#define RESPONSE_LIMIT (1024 * 1024)
#define WIFI_NS "http://www.hp.com/schemas/imaging/cnc/dcsl/2006/05/WifiConfig"

typedef struct {
    char uri[512];
    char model[256];
    int wifi_config;
    int io_mode;
} DeviceInfo;

typedef struct {
    char ssid[128];
    char security[64];
    char mode[64];
    int channel;
    int dbm;
    int signal;
} NetworkInfo;

typedef struct {
    HPMUD_DEVICE dd;
    HPMUD_CHANNEL cd;
    int opened;
} WifiSession;

typedef struct {
    int json;
    int debug;
    const char *device;
    const char *ssid;
    const char *encryption;
    const char *mode;
    int password_stdin;
    int timeout;
} Options;

static void json_string(FILE *out, const char *text)
{
    if (text == NULL) {
        fputs("\"\"", out);
        return;
    }
    fputc('"', out);
    for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
        switch (*p) {
        case '"': fputs("\\\"", out); break;
        case '\\': fputs("\\\\", out); break;
        case '\n': fputs("\\n", out); break;
        case '\r': fputs("\\r", out); break;
        case '\t': fputs("\\t", out); break;
        default:
            if (*p < 0x20) {
                fprintf(out, "\\u%04x", *p);
            } else {
                fputc(*p, out);
            }
        }
    }
    fputc('"', out);
}

static void debug_xml(const char *prefix, const char *xml)
{
    if (xml == NULL) return;
    fprintf(stderr, "DEBUG %s: %s\n", prefix, xml);
}

static void redacted_debug(const char *prefix, const char *xml)
{
    if (xml == NULL) return;
    char *copy = strdup(xml);
    if (copy == NULL) return;
    char *key = strcasestr(copy, "<Key>");
    if (key != NULL) {
        char *end = strcasestr(key, "</Key>");
        if (end != NULL) {
            memcpy(key + 5, "***", 3);
            memmove(key + 8, end, strlen(end) + 1);
        }
    }
    char *phrase = strcasestr(copy, "<PassPhrase>");
    if (phrase != NULL) {
        char *end = strcasestr(phrase, "</PassPhrase>");
        if (end != NULL) {
            memcpy(phrase + 12, "***", 3);
            memmove(phrase + 15, end, strlen(end) + 1);
        }
    }
    fprintf(stderr, "DEBUG %s: %s\n", prefix, copy);
    free(copy);
}

/* ---------- XML utilities ---------- */

static const char *find_open_tag(const char *xml, const char *local, const char *from)
{
    if (xml == NULL || local == NULL) return NULL;
    const char *p = from != NULL ? from : xml;
    while ((p = strchr(p, '<')) != NULL) {
        p++;
        if (*p == '?' || *p == '!' || *p == '/') {
            continue;
        }
        const char *name = p;
        while (*p && *p != '>' && *p != '/' && !isspace((unsigned char)*p)) p++;
        const char *name_end = p;
        const char *colon = memchr(name, ':', (size_t)(name_end - name));
        const char *local_start = colon != NULL ? colon + 1 : name;
        size_t local_len = (size_t)(name_end - local_start);
        if (strlen(local) == local_len && strncasecmp(local_start, local, local_len) == 0) {
            while (*p && *p != '>') p++;
            if (*p == '>') return p + 1;
            return NULL;
        }
        while (*p && *p != '>') p++;
        if (*p == '>') p++;
    }
    return NULL;
}

static const char *find_close_tag(const char *xml, const char *local, const char *from)
{
    if (xml == NULL || local == NULL) return NULL;
    const char *p = from != NULL ? from : xml;
    while ((p = strstr(p, "</")) != NULL) {
        p += 2;
        const char *name = p;
        while (*p && *p != '>' && !isspace((unsigned char)*p)) p++;
        const char *name_end = p;
        const char *colon = memchr(name, ':', (size_t)(name_end - name));
        const char *local_start = colon != NULL ? colon + 1 : name;
        size_t local_len = (size_t)(name_end - local_start);
        if (strlen(local) == local_len && strncasecmp(local_start, local, local_len) == 0) {
            while (*p && *p != '>') p++;
            return *p == '>' ? p + 1 : NULL;
        }
    }
    return NULL;
}

static int xml_unescape(const char *input, char *out, size_t out_size)
{
    size_t used = 0;
    for (const char *p = input; *p && used + 1 < out_size; ) {
        if (*p != '&') {
            out[used++] = *p++;
            continue;
        }
        if (strncmp(p, "&amp;", 5) == 0) { out[used++] = '&'; p += 5; }
        else if (strncmp(p, "&lt;", 4) == 0) { out[used++] = '<'; p += 4; }
        else if (strncmp(p, "&gt;", 4) == 0) { out[used++] = '>'; p += 4; }
        else if (strncmp(p, "&quot;", 6) == 0) { out[used++] = '"'; p += 6; }
        else if (strncmp(p, "&apos;", 6) == 0) { out[used++] = '\''; p += 6; }
        else if (strncmp(p, "&#x", 3) == 0 || strncmp(p, "&#X", 3) == 0) {
            char *end = NULL;
            long value = strtol(p + 3, &end, 16);
            if (end != NULL && end > p + 3 && value > 0 && value < 0x110000) {
                if (value < 0x80) out[used++] = (char)value;
                else if (value < 0x800) {
                    if (used + 2 < out_size) {
                        out[used++] = (char)(0xC0 | (value >> 6));
                        out[used++] = (char)(0x80 | (value & 0x3F));
                    }
                } else if (value < 0x10000) {
                    if (used + 3 < out_size) {
                        out[used++] = (char)(0xE0 | (value >> 12));
                        out[used++] = (char)(0x80 | ((value >> 6) & 0x3F));
                        out[used++] = (char)(0x80 | (value & 0x3F));
                    }
                } else if (used + 4 < out_size) {
                    out[used++] = (char)(0xF0 | (value >> 18));
                    out[used++] = (char)(0x80 | ((value >> 12) & 0x3F));
                    out[used++] = (char)(0x80 | ((value >> 6) & 0x3F));
                    out[used++] = (char)(0x80 | (value & 0x3F));
                }
                p = end + 1;
            } else {
                out[used++] = *p++;
            }
        } else if (strncmp(p, "&#", 2) == 0) {
            char *end = NULL;
            long value = strtol(p + 2, &end, 10);
            if (end != NULL && end > p + 2 && value > 0 && value < 0x80) {
                out[used++] = (char)value;
                p = end + 1;
            } else {
                out[used++] = *p++;
            }
        } else {
            out[used++] = *p++;
        }
    }
    out[used] = '\0';
    return 0;
}

static int extract_tag(const char *xml, const char *local, char *out, size_t out_size)
{
    if (out == NULL || out_size == 0) return -1;
    out[0] = '\0';
    const char *start = find_open_tag(xml, local, xml);
    if (start == NULL) return -1;
    const char *end = find_close_tag(xml, local, start);
    if (end == NULL) return -1;
    const char *close = end;
    while (close > start && close[-1] != '<') close--;
    if (close > start) close--;
    size_t len = (size_t)(close - start);
    while (len > 0 && (start[len - 1] == '\r' || start[len - 1] == '\n' || start[len - 1] == ' ' || start[len - 1] == '\t')) len--;
    while (len > 0 && (*start == '\r' || *start == '\n' || *start == ' ' || *start == '\t')) { start++; len--; }
    if (len >= out_size) len = out_size - 1;
    char tmp[1024];
    if (len >= sizeof(tmp)) len = sizeof(tmp) - 1;
    memcpy(tmp, start, len);
    tmp[len] = '\0';
    xml_unescape(tmp, out, out_size);
    return 0;
}

static int extract_tag_alloc(const char *xml, const char *local, char **out)
{
    *out = NULL;
    const char *start = find_open_tag(xml, local, xml);
    if (start == NULL) return -1;
    const char *end = find_close_tag(xml, local, start);
    if (end == NULL) return -1;
    const char *close = end;
    while (close > start && close[-1] != '<') close--;
    if (close > start) close--;
    size_t len = (size_t)(close - start);
    char *value = malloc(len + 1);
    if (value == NULL) return -1;
    memcpy(value, start, len);
    value[len] = '\0';
    *out = value;
    return 0;
}

static int xml_error_ok(const char *xml)
{
    char error[64] = "";
    if (extract_tag(xml, "ErrorReturn", error, sizeof(error)) != 0) {
        return 0;
    }
    return strcasecmp(error, "ok") == 0;
}

static void xml_escape(const char *input, char *out, size_t out_size)
{
    size_t used = 0;
    for (const char *p = input; *p && used + 1 < out_size; p++) {
        const char *replacement = NULL;
        switch (*p) {
        case '&': replacement = "&amp;"; break;
        case '<': replacement = "&lt;"; break;
        case '>': replacement = "&gt;"; break;
        case '"': replacement = "&quot;"; break;
        case '\'': replacement = "&apos;"; break;
        }
        if (replacement != NULL) {
            size_t length = strlen(replacement);
            if (used + length >= out_size) break;
            memcpy(out + used, replacement, length);
            used += length;
        } else {
            out[used++] = *p;
        }
    }
    out[used] = '\0';
}

/* ---------- HPMUD ---------- */

static int attr_int(const char *attrs, const char *key, int fallback)
{
    const char *p = attrs;
    size_t keylen = strlen(key);
    while (p != NULL && *p) {
        if (strncmp(p, key, keylen) == 0 && p[keylen] == '=') {
            return atoi(p + keylen + 1);
        }
        p = strchr(p, '\n');
        if (p != NULL) p++;
    }
    return fallback;
}

static void attr_string(const char *attrs, const char *key, char *out, size_t out_size)
{
    out[0] = '\0';
    const char *p = attrs;
    size_t keylen = strlen(key);
    while (p != NULL && *p) {
        if (strncmp(p, key, keylen) == 0 && p[keylen] == '=') {
            const char *value = p + keylen + 1;
            const char *end = strchr(value, '\n');
            size_t len = end != NULL ? (size_t)(end - value) : strlen(value);
            if (len >= out_size) len = out_size - 1;
            memcpy(out, value, len);
            out[len] = '\0';
            return;
        }
        p = strchr(p, '\n');
        if (p != NULL) p++;
    }
}

static int probe_devices(DeviceInfo *devices, int max_devices)
{
    char buffer[HPMUD_BUFFER_SIZE * 2];
    int count = 0;
    int bytes = 0;
    memset(buffer, 0, sizeof(buffer));
    if (hpmud_probe_devices(HPMUD_BUS_USB, buffer, sizeof(buffer), &count, &bytes) != HPMUD_R_OK) {
        return 0;
    }

    int found = 0;
    char *save = NULL;
    for (char *line = strtok_r(buffer, "\n", &save); line != NULL && found < max_devices; line = strtok_r(NULL, "\n", &save)) {
        char *p = line;
        if (strncmp(p, "direct ", 7) == 0) p += 7;
        while (*p == ' ' || *p == '\t') p++;
        if (*p == '\0' || strncmp(p, "hp:", 3) != 0) continue;

        char *end = p;
        while (*end && !isspace((unsigned char)*end)) end++;
        size_t len = (size_t)(end - p);
        if (len == 0 || len >= sizeof(devices[found].uri)) continue;
        memcpy(devices[found].uri, p, len);
        devices[found].uri[len] = '\0';

        char attrs[8192] = "";
        int attr_bytes = 0;
        if (hpmud_get_model_attributes(devices[found].uri, attrs, sizeof(attrs), &attr_bytes) != HPMUD_R_OK) {
            devices[found].wifi_config = 0;
            devices[found].io_mode = HPMUD_DOT4_MODE;
        } else {
            devices[found].wifi_config = attr_int(attrs, "wifi-config", 0);
            devices[found].io_mode = attr_int(attrs, "io-mfp-mode", HPMUD_DOT4_MODE);
            attr_string(attrs, "model1", devices[found].model, sizeof(devices[found].model));
        }
        if (devices[found].model[0] == '\0') {
            hpmud_get_uri_model(devices[found].uri, devices[found].model, sizeof(devices[found].model));
        }
        found++;
    }
    return found;
}

static int session_open(const DeviceInfo *device, WifiSession *session)
{
    memset(session, 0, sizeof(*session));
    enum HPMUD_IO_MODE modes[3];
    modes[0] = (enum HPMUD_IO_MODE)device->io_mode;
    modes[1] = HPMUD_DOT4_MODE;
    modes[2] = HPMUD_UNI_MODE;

    HPMUD_DEVICE dd = -1;
    enum HPMUD_RESULT result = HPMUD_R_INVALID_DEVICE;
    for (int i = 0; i < 3; i++) {
        if (i > 0 && modes[i] == modes[0]) continue;
        result = hpmud_open_device(device->uri, modes[i], &dd);
        if (result == HPMUD_R_OK) break;
    }
    if (result != HPMUD_R_OK) {
        fprintf(stderr, "No se pudo abrir la impresora por USB (código %d).\n", result);
        return -1;
    }

    HPMUD_CHANNEL cd = -1;
    result = hpmud_open_channel(dd, HPMUD_S_WIFI_CHANNEL, &cd);
    if (result != HPMUD_R_OK) {
        fprintf(stderr, "No se pudo abrir el canal de configuración WiFi (código %d).\n", result);
        hpmud_close_device(dd);
        return -1;
    }
    session->dd = dd;
    session->cd = cd;
    session->opened = 1;
    return 0;
}

static void session_close(WifiSession *session)
{
    if (!session->opened) return;
    hpmud_close_channel(session->dd, session->cd);
    hpmud_close_device(session->dd);
    session->opened = 0;
}

static int channel_write_all(WifiSession *session, const char *data, int length)
{
    int written_total = 0;
    while (written_total < length) {
        int written = 0;
        enum HPMUD_RESULT result = hpmud_write_channel(
            session->dd, session->cd,
            data + written_total, length - written_total,
            10, &written
        );
        if (result != HPMUD_R_OK || written <= 0) {
            return -1;
        }
        written_total += written;
    }
    return 0;
}

static int channel_read_all(WifiSession *session, char **out)
{
    size_t capacity = HPMUD_BUFFER_SIZE;
    size_t used = 0;
    char *data = malloc(capacity);
    if (data == NULL) return -1;
    data[0] = '\0';

    int first = 1;
    for (int attempt = 0; attempt < 32; attempt++) {
        if (used + HPMUD_BUFFER_SIZE + 1 > capacity) {
            size_t next = capacity * 2;
            char *grown = realloc(data, next);
            if (grown == NULL) { free(data); return -1; }
            data = grown;
            capacity = next;
        }
        int bytes = 0;
        enum HPMUD_RESULT result = hpmud_read_channel(
            session->dd, session->cd,
            data + used, (int)(capacity - used - 1),
            first ? 30 : 2, &bytes
        );
        if (bytes > 0) {
            used += (size_t)bytes;
            data[used] = '\0';
            first = 0;
        }
        if (result == HPMUD_R_IO_TIMEOUT || result == HPMUD_R_OK) {
            if (bytes <= 0) break;
        } else if (result != HPMUD_R_OK && bytes <= 0) {
            if (used == 0) { free(data); return -1; }
            break;
        }
        if (used >= RESPONSE_LIMIT) break;
    }
    if (used == 0) {
        free(data);
        return -1;
    }
    *out = data;
    return 0;
}

static int wifi_transact(WifiSession *session, const char *body, char **response, int debug)
{
    char request[16384];
    int written = snprintf(
        request, sizeof(request),
        "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
        "<WiFiConfig xmlns=\"%s\">\n%s\n</WiFiConfig>",
        WIFI_NS, body
    );
    if (written < 0 || (size_t)written >= sizeof(request)) return -1;
    if (debug) redacted_debug("request", request);
    if (channel_write_all(session, request, written) != 0) return -1;
    if (channel_read_all(session, response) != 0) return -1;
    if (debug) redacted_debug("response", *response);
    return 0;
}

/* ---------- protocol operations ---------- */

static int get_adaptor(WifiSession *session, char *id, size_t id_size, char *name, size_t name_size, char *mac, size_t mac_size, int debug)
{
    char *response = NULL;
    if (wifi_transact(session, "<GetAdaptorListRequest></GetAdaptorListRequest>", &response, debug) != 0) {
        return -1;
    }
    if (!xml_error_ok(response)) {
        fprintf(stderr, "El listado de adaptadores devolvió un error.\n");
        free(response);
        return -1;
    }

    char length_text[32] = "";
    extract_tag(response, "AdaptorListLength", length_text, sizeof(length_text));
    int count = atoi(length_text);
    if (count <= 0) {
        free(response);
        return -1;
    }

    int found = 0;
    const char *p = response;
    while (found < count) {
        const char *start = find_open_tag(p, "AdaptorInfo", p);
        if (start == NULL) break;
        const char *end = find_close_tag(p, "AdaptorInfo", start);
        if (end == NULL) break;
        size_t len = (size_t)(end - start);
        char *block = malloc(len + 1);
        if (block == NULL) break;
        memcpy(block, start, len);
        block[len] = '\0';

        char type[64] = "";
        char candidate_id[64] = "";
        char candidate_name[128] = "";
        char candidate_mac[64] = "";
        extract_tag(block, "AdaptorType", type, sizeof(type));
        extract_tag(block, "AdaptorID", candidate_id, sizeof(candidate_id));
        extract_tag(block, "AdaptorName", candidate_name, sizeof(candidate_name));
        extract_tag(block, "MACAddress", candidate_mac, sizeof(candidate_mac));
        if (strcasestr(type, "wifi") != NULL || strcasestr(candidate_name, "wifi") != NULL) {
            snprintf(id, id_size, "%s", candidate_id);
            snprintf(name, name_size, "%s", candidate_name);
            snprintf(mac, mac_size, "%s", candidate_mac);
            found = 1;
            free(block);
            break;
        }
        free(block);
        p = end;
    }
    free(response);
    return found ? 0 : -1;
}

static int set_adaptor_power(WifiSession *session, const char *id, int debug)
{
    char body[256];
    snprintf(body, sizeof(body),
             "<SetAdaptorPowerRequest><AdaptorID>%s</AdaptorID><PowerState>PowerOn</PowerState></SetAdaptorPowerRequest>",
             id);
    char *response = NULL;
    if (wifi_transact(session, body, &response, debug) != 0) return -1;
    int ok = xml_error_ok(response);
    free(response);
    return ok ? 0 : -1;
}

static int scan_entries_from_xml(const char *xml, NetworkInfo *networks, int max_networks, int *count)
{
    int added = 0;
    const char *p = xml;
    while (*count < max_networks) {
        const char *start = find_open_tag(p, "ScanEntry", p);
        if (start == NULL) break;
        const char *end = find_close_tag(p, "ScanEntry", start);
        if (end == NULL) break;
        size_t len = (size_t)(end - start);
        char *block = malloc(len + 1);
        if (block == NULL) break;
        memcpy(block, start, len);
        block[len] = '\0';

        NetworkInfo info;
        memset(&info, 0, sizeof(info));
        extract_tag(block, "SSID", info.ssid, sizeof(info.ssid));
        extract_tag(block, "Security", info.security, sizeof(info.security));
        if (info.security[0] == '\0') extract_tag(block, "EncryptionType", info.security, sizeof(info.security));
        extract_tag(block, "CommunicationMode", info.mode, sizeof(info.mode));
        if (info.mode[0] == '\0') info.mode[0] = '\0';
        char temporary[64] = "";
        if (extract_tag(block, "Channel", temporary, sizeof(temporary)) == 0) info.channel = atoi(temporary);
        if (extract_tag(block, "DBM", temporary, sizeof(temporary)) == 0) info.dbm = atoi(temporary);
        if (extract_tag(block, "SignalStrength", temporary, sizeof(temporary)) == 0) info.signal = atoi(temporary);

        if (info.ssid[0] != '\0') {
            int duplicate = 0;
            for (int i = 0; i < *count; i++) {
                if (strcasecmp(networks[i].ssid, info.ssid) == 0) { duplicate = 1; break; }
            }
            if (!duplicate) {
                networks[*count] = info;
                (*count)++;
                added++;
            }
        }
        free(block);
        p = end;
    }
    return added;
}

static int scan_networks(WifiSession *session, const char *adaptor_name, NetworkInfo *networks, int max_networks, int *count, int debug)
{
    *count = 0;
    const char *state = "NewScan";
    for (int attempt = 0; attempt < 24; attempt++) {
        char body[512];
        snprintf(body, sizeof(body),
                 "<UndirectedScanRequest><ScanState>%s</ScanState></UndirectedScanRequest>",
                 state);
        char *response = NULL;
        if (wifi_transact(session, body, &response, debug) != 0) return -1;

        char error[64] = "";
        extract_tag(response, "ErrorReturn", error, sizeof(error));
        if (error[0] && strcasecmp(error, "ok") != 0) {
            fprintf(stderr, "El escaneo WiFi devolvió: %s\n", error);
            free(response);
            return -1;
        }
        scan_entries_from_xml(response, networks, max_networks, count);

        char next_state[64] = "";
        extract_tag(response, "ScanState", next_state, sizeof(next_state));
        int complete = strcasestr(next_state, "ScanComplete") != NULL;
        free(response);
        if (complete) break;
        state = "ResumeScan";
        sleep(1);
    }
    if (debug && adaptor_name != NULL) fprintf(stderr, "DEBUG adaptador=%s\n", adaptor_name);
    return 0;
}

static int get_ip_configuration(WifiSession *session, const char *adaptor_id, char *ip, size_t ip_size, char *address_mode, size_t mode_size, int debug)
{
    char body[256];
    snprintf(body, sizeof(body),
             "<GetIPConfigurationRequest><AdaptorID>%s</AdaptorID></GetIPConfigurationRequest>",
             adaptor_id);
    char *response = NULL;
    if (wifi_transact(session, body, &response, debug) != 0) return -1;
    char error[64] = "";
    extract_tag(response, "ErrorReturn", error, sizeof(error));
    int ok = error[0] == '\0' || strcasecmp(error, "ok") == 0;
    extract_tag(response, "IPAddress", ip, ip_size);
    extract_tag(response, "AddressMode", address_mode, mode_size);
    free(response);
    return ok ? 0 : -1;
}

static int associate(WifiSession *session, const char *ssid, const char *mode, const char *security, const char *password, int debug)
{
    char escaped_ssid[512];
    char escaped_key[1024];
    char escaped_mode[128];
    char escaped_security[128];
    xml_escape(ssid, escaped_ssid, sizeof(escaped_ssid));
    xml_escape(password, escaped_key, sizeof(escaped_key));
    xml_escape(mode, escaped_mode, sizeof(escaped_mode));
    xml_escape(security, escaped_security, sizeof(escaped_security));

    char body[4096];
    snprintf(body, sizeof(body),
             "<AssociateRequest>"
             "<SSID>%s</SSID>"
             "<CommunicationMode>%s</CommunicationMode>"
             "<EncryptionType>%s</EncryptionType>"
             "<EncryptedParameters>False</EncryptedParameters>"
             "<Key>%s</Key>"
             "</AssociateRequest>",
             escaped_ssid, escaped_mode, escaped_security, escaped_key);

    char *response = NULL;
    if (wifi_transact(session, body, &response, debug) != 0) return -1;
    char error[64] = "";
    extract_tag(response, "ErrorReturn", error, sizeof(error));
    int ok = error[0] == '\0' || strcasecmp(error, "ok") == 0;
    free(response);
    return ok ? 0 : -1;
}

/* ---------- utility ---------- */

static void format_mac(const char *raw, char *out, size_t out_size)
{
    if (raw == NULL || out_size == 0) {
        if (out_size > 0) out[0] = '\0';
        return;
    }
    size_t len = strlen(raw);
    int all_hex = (len == 12);
    for (size_t i = 0; i < len && all_hex; i++) {
        if (!isxdigit((unsigned char)raw[i])) all_hex = 0;
    }
    if (!all_hex) {
        snprintf(out, out_size, "%s", raw);
        return;
    }
    char upper[13];
    for (int i = 0; i < 12; i++) upper[i] = (char)toupper((unsigned char)raw[i]);
    upper[12] = '\0';
    snprintf(out, out_size, "%c%c:%c%c:%c%c:%c%c:%c%c:%c%c",
             upper[0], upper[1], upper[2], upper[3], upper[4], upper[5],
             upper[6], upper[7], upper[8], upper[9], upper[10], upper[11]);
}

static int ip_in_local_subnet(const char *ip)
{
    struct in_addr target;
    if (ip == NULL || ip[0] == '\0' || inet_pton(AF_INET, ip, &target) != 1) return 0;

    struct ifaddrs *interfaces = NULL;
    if (getifaddrs(&interfaces) != 0) return 0;
    int same = 0;
    for (struct ifaddrs *item = interfaces; item != NULL; item = item->ifa_next) {
        if (item->ifa_addr == NULL || item->ifa_netmask == NULL) continue;
        if (item->ifa_addr->sa_family != AF_INET) continue;
        if ((item->ifa_flags & IFF_UP) == 0 || (item->ifa_flags & IFF_LOOPBACK) != 0) continue;
        struct sockaddr_in *address = (struct sockaddr_in *)item->ifa_addr;
        struct sockaddr_in *mask = (struct sockaddr_in *)item->ifa_netmask;
        if (mask->sin_addr.s_addr == 0) continue;
        if ((address->sin_addr.s_addr & mask->sin_addr.s_addr) ==
            (target.s_addr & mask->sin_addr.s_addr)) {
            same = 1;
            break;
        }
    }
    freeifaddrs(interfaces);
    return same;
}

static int find_network(NetworkInfo *networks, int count, const char *ssid, NetworkInfo *out)
{
    for (int i = 0; i < count; i++) {
        if (strcasecmp(networks[i].ssid, ssid) == 0) {
            *out = networks[i];
            return 0;
        }
    }
    return -1;
}

static int read_password(char *password, size_t size, int force_stdin)
{
    if (!force_stdin && isatty(STDIN_FILENO)) {
        char *entered = getpass("Contraseña WiFi: ");
        if (entered == NULL) return -1;
        snprintf(password, size, "%s", entered);
        return 0;
    }
    if (fgets(password, (int)size, stdin) == NULL) return -1;
    size_t len = strlen(password);
    while (len > 0 && (password[len - 1] == '\n' || password[len - 1] == '\r')) {
        password[--len] = '\0';
    }
    return len > 0 ? 0 : -1;
}

static void usage(FILE *out)
{
    fprintf(out,
        "Uso: hp-wificonfig <list|scan|connect|status> [opciones]\n\n"
        "Opciones:\n"
        "  --json                 salida JSON\n"
        "  --device URI           impresora USB (si se omite, se detecta)\n"
        "  --ssid SSID            red WiFi\n"
        "  --password-stdin       leer contraseña de stdin\n"
        "  --encryption TIPO      forzar tipo (por defecto WPA_PSK)\n"
        "  --mode MODO            Infrastructure por defecto\n"
        "  --timeout SEGUNDOS     espera máxima para obtener IP (90)\n"
        "  --debug                mostrar XML de depuración (contraseña oculta)\n"
        "  -h, --help             esta ayuda\n");
}

static int first_supported_device(DeviceInfo *devices, int count, DeviceInfo *out)
{
    for (int i = 0; i < count; i++) {
        if (devices[i].wifi_config == 1) {
            *out = devices[i];
            return 0;
        }
    }
    return -1;
}

static int output_list(DeviceInfo *devices, int count, int json)
{
    if (json) {
        printf("{\"ok\":true,\"devices\":[");
        for (int i = 0; i < count; i++) {
            if (i > 0) printf(",");
            printf("{\"uri\":");
            json_string(stdout, devices[i].uri);
            printf(",\"model\":");
            json_string(stdout, devices[i].model);
            printf(",\"wifiConfig\":%d,\"supported\":%s}",
                   devices[i].wifi_config,
                   devices[i].wifi_config == 1 ? "true" : "false");
        }
        printf("]}\n");
    } else {
        if (count == 0) {
            printf("No se encontraron impresoras HP por USB.\n");
        }
        for (int i = 0; i < count; i++) {
            printf("%s\n  Modelo: %s\n  WiFi USB: %s\n",
                   devices[i].uri,
                   devices[i].model[0] ? devices[i].model : "desconocido",
                   devices[i].wifi_config == 1 ? "sí" : "no");
        }
    }
    return 0;
}

static int output_scan(const char *uri, const char *mac, NetworkInfo *networks, int count, int json)
{
    if (json) {
        printf("{\"ok\":true,\"device\":");
        json_string(stdout, uri);
        printf(",\"mac\":");
        json_string(stdout, mac);
        printf(",\"networks\":[");
        for (int i = 0; i < count; i++) {
            if (i > 0) printf(",");
            printf("{\"ssid\":");
            json_string(stdout, networks[i].ssid);
            printf(",\"security\":");
            json_string(stdout, networks[i].security);
            printf(",\"mode\":");
            json_string(stdout, networks[i].mode);
            printf(",\"signal\":%d,\"dbm\":%d,\"channel\":%d}",
                   networks[i].signal, networks[i].dbm, networks[i].channel);
        }
        printf("]}\n");
    } else {
        if (mac != NULL && mac[0] != '\0') printf("MAC WiFi: %s\n", mac);
        printf("Redes encontradas: %d\n", count);
        for (int i = 0; i < count; i++) {
            printf("  %s  [%s]  señal %d/5\n",
                   networks[i].ssid,
                   networks[i].security[0] ? networks[i].security : "?",
                   networks[i].signal);
        }
    }
    return 0;
}

static int output_connect(const char *ssid, const char *mac, const char *ip, const char *mode, int connected, int associated, const char *message, int json)
{
    if (json) {
        printf("{\"ok\":true,\"connected\":%s,\"associated\":%s,\"ssid\":",
               connected ? "true" : "false",
               associated ? "true" : "false");
        json_string(stdout, ssid);
        printf(",\"mac\":");
        json_string(stdout, mac != NULL ? mac : "");
        printf(",\"ip\":");
        json_string(stdout, ip != NULL ? ip : "");
        printf(",\"addressMode\":");
        json_string(stdout, mode != NULL ? mode : "");
        printf(",\"sameSubnet\":%s,\"message\":",
               ip_in_local_subnet(ip) ? "true" : "false");
        json_string(stdout, message != NULL ? message : "");
        printf("}\n");
    } else {
        if (mac != NULL && mac[0] != '\0') printf("MAC WiFi: %s\n", mac);
        printf("Red: %s\nIP: %s\nModo: %s\n", ssid, ip != NULL ? ip : "", mode != NULL ? mode : "");
        if (message != NULL && message[0] != '\0') printf("%s\n", message);
    }
    return connected ? 0 : 1;
}

static int output_error(const char *error, int json)
{
    if (json) {
        printf("{\"ok\":false,\"error\":");
        json_string(stdout, error);
        printf("}\n");
    } else {
        fprintf(stderr, "%s\n", error);
    }
    return 1;
}

int main(int argc, char **argv)
{
    Options options;
    memset(&options, 0, sizeof(options));
    options.timeout = 90;
    options.mode = "Infrastructure";
    options.encryption = "WPA_PSK";

    static struct option long_options[] = {
        {"json", no_argument, NULL, 'j'},
        {"debug", no_argument, NULL, 'g'},
        {"device", required_argument, NULL, 'd'},
        {"ssid", required_argument, NULL, 's'},
        {"password-stdin", no_argument, NULL, 'p'},
        {"encryption", required_argument, NULL, 'e'},
        {"mode", required_argument, NULL, 'm'},
        {"timeout", required_argument, NULL, 't'},
        {"help", no_argument, NULL, 'h'},
        {NULL, 0, NULL, 0}
    };

    int option = 0;
    while ((option = getopt_long(argc, argv, "jgd:s:pe:m:t:h", long_options, NULL)) != -1) {
        switch (option) {
        case 'j': options.json = 1; break;
        case 'g': options.debug = 1; break;
        case 'd': options.device = optarg; break;
        case 's': options.ssid = optarg; break;
        case 'p': options.password_stdin = 1; break;
        case 'e': options.encryption = optarg; break;
        case 'm': options.mode = optarg; break;
        case 't': options.timeout = atoi(optarg); break;
        case 'h': usage(stdout); return 0;
        default: usage(stderr); return 2;
        }
    }
    if (optind >= argc) {
        usage(stderr);
        return 2;
    }
    const char *command = argv[optind];

    DeviceInfo devices[MAX_DEVICES];
    int device_count = probe_devices(devices, MAX_DEVICES);

    if (strcmp(command, "list") == 0) {
        return output_list(devices, device_count, options.json);
    }

    DeviceInfo device;
    if (options.device != NULL) {
        memset(&device, 0, sizeof(device));
        snprintf(device.uri, sizeof(device.uri), "%s", options.device);
        char attrs[8192] = "";
        int attr_bytes = 0;
        if (hpmud_get_model_attributes(device.uri, attrs, sizeof(attrs), &attr_bytes) == HPMUD_R_OK) {
            device.wifi_config = attr_int(attrs, "wifi-config", 0);
            device.io_mode = attr_int(attrs, "io-mfp-mode", HPMUD_DOT4_MODE);
            attr_string(attrs, "model1", device.model, sizeof(device.model));
        } else {
            device.wifi_config = 1;
            device.io_mode = HPMUD_DOT4_MODE;
        }
    } else if (first_supported_device(devices, device_count, &device) != 0) {
        return output_error("No se encontró una impresora HP compatible por USB. Conéctala con el cable USB y vuelve a intentarlo.", options.json);
    }

    if (device.wifi_config != 1) {
        return output_error("Esta impresora no usa el protocolo USB XML de configuración WiFi. Puede requerir otro backend.", options.json);
    }

    WifiSession session;
    if (session_open(&device, &session) != 0) {
        return output_error("No se pudo abrir el canal WiFi por USB. Comprueba que la impresora esté encendida y conectada.", options.json);
    }

    char adaptor_id[64] = "";
    char adaptor_name[128] = "";
    char adaptor_mac[64] = "";
    char mac[32] = "";
    if (get_adaptor(&session, adaptor_id, sizeof(adaptor_id), adaptor_name, sizeof(adaptor_name), adaptor_mac, sizeof(adaptor_mac), options.debug) != 0) {
        session_close(&session);
        return output_error("La impresora no ha devuelto ningún adaptador WiFi.", options.json);
    }
    format_mac(adaptor_mac, mac, sizeof(mac));
    if (set_adaptor_power(&session, adaptor_id, options.debug) != 0) {
        session_close(&session);
        return output_error("No se pudo encender la radio WiFi de la impresora.", options.json);
    }

    NetworkInfo networks[MAX_NETWORKS];
    int network_count = 0;
    if (strcmp(command, "scan") == 0) {
        if (scan_networks(&session, adaptor_name, networks, MAX_NETWORKS, &network_count, options.debug) != 0) {
            session_close(&session);
            return output_error("No se pudieron escanear las redes WiFi.", options.json);
        }
        session_close(&session);
        return output_scan(device.uri, mac, networks, network_count, options.json);
    }

    if (strcmp(command, "status") == 0) {
        char ip[64] = "";
        char address_mode[64] = "";
        int status = get_ip_configuration(&session, adaptor_id, ip, sizeof(ip), address_mode, sizeof(address_mode), options.debug);
        session_close(&session);
        if (status != 0) {
            return output_error("No se pudo consultar el estado de red de la impresora.", options.json);
        }
        int has_address = ip[0] != '\0' && strcmp(ip, "0.0.0.0") != 0;
        int link_local = strncmp(ip, "169.254.", 8) == 0;
        int same_subnet = ip_in_local_subnet(ip);
        int associated = has_address || (address_mode[0] != '\0' && strcasecmp(address_mode, "Unknown") != 0);
        int connected = has_address && !link_local && same_subnet;
        const char *message = connected
            ? "La impresora tiene una IP válida en la misma red que el Mac."
            : link_local
                ? "La impresora está asociada a la red, pero no ha recibido una IP DHCP válida (AutoIP). Revisa el DHCP de la red de 2,4 GHz."
                : has_address && !same_subnet
                    ? "La impresora tiene una IP, pero está en otra subred distinta a la del Mac. Para usarla desde este Mac, conecta el Mac a la misma red que la impresora o conecta la impresora a la red del Mac."
                    : "La impresora aún no tiene una IP de red.";
        return output_connect(options.ssid != NULL ? options.ssid : "", mac, ip, address_mode, connected, associated, message, options.json);
    }

    if (strcmp(command, "connect") == 0) {
        if (options.ssid == NULL || options.ssid[0] == '\0') {
            session_close(&session);
            return output_error("Falta --ssid.", options.json);
        }

        NetworkInfo selected;
        memset(&selected, 0, sizeof(selected));
        int found = -1;
        if (scan_networks(&session, adaptor_name, networks, MAX_NETWORKS, &network_count, options.debug) == 0) {
            found = find_network(networks, network_count, options.ssid, &selected);
        }
        const char *security = options.encryption;
        const char *mode = options.mode;
        if (found == 0) {
            if (selected.security[0] != '\0') security = selected.security;
            if (selected.mode[0] != '\0') mode = selected.mode;
        }

        char password[512] = "";
        if (read_password(password, sizeof(password), options.password_stdin) != 0) {
            session_close(&session);
            return output_error("No se pudo leer la contraseña WiFi.", options.json);
        }

        if (associate(&session, options.ssid, mode, security, password, options.debug) != 0) {
            session_close(&session);
            return output_error("La impresora rechazó la configuración WiFi. Comprueba la red y la contraseña.", options.json);
        }

        char ip[64] = "0.0.0.0";
        char address_mode[64] = "";
        int connected = 0;
        int associated = 0;
        for (int waited = 0; waited <= options.timeout; waited += 3) {
            if (get_ip_configuration(&session, adaptor_id, ip, sizeof(ip), address_mode, sizeof(address_mode), options.debug) == 0) {
                int has_address = ip[0] != '\0' && strcmp(ip, "0.0.0.0") != 0;
                int link_local = strncmp(ip, "169.254.", 8) == 0;
                if (has_address) associated = 1;
                if (has_address && !link_local) {
                    connected = 1;
                    break;
                }
            }
            sleep(3);
        }
        session_close(&session);

        int has_address = ip[0] != '\0' && strcmp(ip, "0.0.0.0") != 0;
        int link_local = strncmp(ip, "169.254.", 8) == 0;
        int same_subnet = ip_in_local_subnet(ip);
        connected = has_address && !link_local && same_subnet;
        const char *message = connected
            ? "La impresora se ha conectado a la red WiFi con una IP válida en la misma red que el Mac."
            : link_local
                ? "La impresora se ha asociado a la red, pero no ha recibido una IP DHCP válida (AutoIP). Revisa el DHCP de la red de 2,4 GHz."
                : has_address && !same_subnet
                    ? "La impresora ha recibido una IP, pero está en otra subred distinta a la del Mac. Para usarla desde este Mac, conecta el Mac a la misma red que la impresora o conecta la impresora a la red del Mac."
                    : "La configuración se envió, pero la impresora todavía no tiene IP. Espera un momento y consulta el informe de red.";
        return output_connect(options.ssid, mac, ip, address_mode, connected, associated, message, options.json);
    }

    session_close(&session);
    usage(stderr);
    return 2;
}
