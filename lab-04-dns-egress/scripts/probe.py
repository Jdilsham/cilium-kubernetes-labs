"""Run inside the Minikube client. Probe one fresh IPv4 lookup per host."""
import socket
import ssl
import sys

def probe(host):
    print(f"\n{host}")
    try:
        # Absolute DNS names avoid Kubernetes search suffixes.
        address = socket.getaddrinfo(host + ".", 443, socket.AF_INET, socket.SOCK_STREAM)[0][4]
    except socket.gaierror as error:
        print("  DNS failed:", error, "| HTTPS skipped")
        return "dns-failed"
    print("  DNS OK:", address[0])
    try:
        raw = socket.create_connection(address, timeout=5)
    except OSError as error:
        print("  TCP 443 failed:", error)
        return "tcp-failed"
    print("  TCP 443 OK")
    try:
        with raw, ssl.create_default_context().wrap_socket(raw, server_hostname=host) as tls:
            request = (f"GET / HTTP/1.1\r\nHost: {host}\r\n"
                       "User-Agent: Cilium-Lab04\r\nConnection: close\r\n\r\n")
            tls.sendall(request.encode("ascii"))
            with tls.makefile("rb") as stream:
                line = stream.readline(1024).decode("ascii", "replace").strip()
            if line.startswith("HTTP/"):
                print("  HTTPS reached:", line)
                return "reached"
            print("  Unexpected response:", line)
    except OSError as error:
        print("  TLS or HTTP failed:", error)
    return "other"

expected = {"baseline": ("reached", "reached"), "isolate": ("dns-failed", "dns-failed"),
            "dns": ("tcp-failed", "tcp-failed"), "https": ("reached", "tcp-failed"),
            "strict": ("reached", "dns-failed")}
if __name__ == "__main__":
    stage = sys.argv[1] if len(sys.argv) > 1 else "observe"
    if stage not in (*expected, "observe"):
        sys.exit("Choose baseline, isolate, dns, https, strict or observe")
    result = tuple(probe(h) for h in ("api.github.com", "example.com"))
    if stage != "observe":
        print("\nExpected:", expected[stage], "| Observed:", result)
        if result != expected[stage]:
            sys.exit("CHECK: review policy status and Hubble, then repeat.")
        print("MATCH: results fit this stage. Confirm the cause in Hubble.")
