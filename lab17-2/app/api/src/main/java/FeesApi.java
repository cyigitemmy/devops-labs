import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpHandler;
import com.sun.net.httpserver.HttpServer;
import io.prometheus.metrics.core.metrics.Counter;
import io.prometheus.metrics.core.metrics.GaugeWithCallback;
import io.prometheus.metrics.core.metrics.Histogram;
import io.prometheus.metrics.exporter.httpserver.MetricsHandler;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.Executors;

/** Fees API: stores payments in PostgreSQL and queues each one for a receipt. */
public class FeesApi {
    static final String DB_URL = "jdbc:postgresql://" + env("DB_HOST") + ":5432/" + env("DB_NAME");

    // Measurements for Prometheus
    static final Histogram REQUESTS = Histogram.builder()
            .name("fees_api_request_duration_seconds")
            .help("Time to answer a request")
            .labelNames("method", "status").classicOnly()
            .classicUpperBounds(0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5)
            .register();
    static final Counter PAYMENTS = Counter.builder()
            .name("fees_payments_total").help("Payments that were saved")
            .register();

    /** Asks the database at each visit of Prometheus. No answer, no number. */
    static void measureWaiting() {
        GaugeWithCallback.builder().name("fees_receipts_waiting")
                .help("Payments that have no receipt yet").callback(gauge -> {
            try (var c = db(); var s = c.createStatement();
                 var r = s.executeQuery("SELECT count(*) FROM payments"
                         + " WHERE receipt IS NULL")) {
                r.next();
                gauge.call(r.getInt(1));
            } catch (SQLException e) {
                System.err.println("WARNING cannot count receipts: "
                        + e.getMessage());
            }
        }).register();
    }

    /** Puts a clock around the work, and writes down how it ended. */
    static HttpHandler measured(HttpHandler work) {
        return x -> {
            long begin = System.nanoTime();
            try {
                work.handle(x);
            } finally {
                REQUESTS.labelValues(x.getRequestMethod(), String.valueOf(x.getResponseCode()))
                        .observe((System.nanoTime() - begin) / 1e9);
            }
        };
    }

    static String env(String name) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            System.err.println("ERROR missing environment variable " + name);
            System.exit(1);
        }
        return value;
    }

    static Connection db() throws SQLException {
        return DriverManager.getConnection(DB_URL, env("DB_USER"), env("DB_PASSWORD"));
    }

    /** Sends one command to Redis in its text protocol and returns the first reply line. */
    static String redis(String... words) throws IOException {
        try (var socket = new Socket()) {
            socket.connect(new InetSocketAddress(env("QUEUE_HOST"), 6379), 2000);
            socket.setSoTimeout(2000);
            var out = new StringBuilder("*" + words.length + "\r\n");
            for (String w : words) {
                out.append("$").append(w.getBytes(StandardCharsets.UTF_8).length).append("\r\n").append(w).append("\r\n");
            }
            socket.getOutputStream().write(out.toString().getBytes(StandardCharsets.UTF_8));
            var in = new java.io.BufferedReader(new java.io.InputStreamReader(socket.getInputStream()));
            String reply = in.readLine();
            if (reply == null || reply.startsWith("-")) throw new IOException("queue replied: " + reply);
            return reply;
        }
    }

    public static void main(String[] args) throws Exception {
        try (var c = db(); var s = c.createStatement()) {
            s.execute("CREATE TABLE IF NOT EXISTS payments (id SERIAL PRIMARY KEY,"
                    + " student TEXT NOT NULL, amount INTEGER NOT NULL CHECK (amount > 0), receipt TEXT)");
        } catch (SQLException e) {
            System.err.println("ERROR cannot reach database at " + env("DB_HOST") + ": " + e.getMessage());
            System.exit(1);
        }
        HttpServer server = HttpServer.create(new InetSocketAddress(8081), 0);
        server.setExecutor(Executors.newVirtualThreadPerTaskExecutor());
        server.createContext("/health", FeesApi::health);
        measureWaiting();
        server.createContext("/payments", measured(FeesApi::payments));
        server.createContext("/metrics", new MetricsHandler());
        server.start();
        System.out.println("fees-api listening on port 8081");
    }

    static void health(HttpExchange x) throws IOException {
        try (var c = db()) {
            redis("PING");
            reply(x, 200, "{\"status\":\"ok\"}");
        } catch (Exception e) {
            reply(x, 503, "{\"status\":\"unavailable\"}");
        }
    }

    static void payments(HttpExchange x) throws IOException {
        try (var c = db()) {
            if (x.getRequestMethod().equals("POST")) {
                Map<String, String> form = form(new String(x.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
                String student = form.getOrDefault("student", "").trim();
                if (!student.matches("[\\p{L}\\p{M}\\p{N} .'/-]{1,60}")) {
                    reply(x, 400, "{\"error\":\"student name is missing or not valid\"}");
                    return;
                }
                int amount = Integer.parseInt(form.getOrDefault("amount", ""));
                if (amount < 1) throw new NumberFormatException();
                try (var s = c.prepareStatement("INSERT INTO payments (student, amount) VALUES (?, ?) RETURNING id")) {
                    s.setString(1, student);
                    s.setInt(2, amount);
                    var r = s.executeQuery();
                    r.next();
                    PAYMENTS.inc();
                    // The payment is already saved. If the queue is down, do not report a
                    // failure, or the payer will pay twice. The worker finds it later.
                    try {
                        redis("LPUSH", "receipts", r.getString(1));
                    } catch (IOException e) {
                        System.err.println("WARNING payment " + r.getInt(1) + " saved but not queued: " + e.getMessage());
                    }
                    reply(x, 201, "{\"id\":" + r.getInt(1) + "}");
                }
                return;
            }
            var json = new StringBuilder("[");
            try (var s = c.createStatement(); var r = s.executeQuery(
                    "SELECT id, student, amount, receipt FROM payments ORDER BY id DESC LIMIT 50")) {
                while (r.next()) {
                    String receipt = r.getString(4) == null ? "null" : "\"" + r.getString(4) + "\"";
                    json.append(json.length() > 1 ? "," : "").append("{\"id\":").append(r.getInt(1))
                        .append(",\"student\":\"").append(r.getString(2)).append("\",\"amount\":").append(r.getInt(3))
                        .append(",\"receipt\":").append(receipt).append("}");
                }
            }
            reply(x, 200, json.append("]").toString());
        } catch (NumberFormatException e) {
            reply(x, 400, "{\"error\":\"amount must be a whole number above zero\"}");
        } catch (Exception e) {
            System.err.println("ERROR " + e.getMessage());
            reply(x, 500, "{\"error\":\"payment service problem\"}");
        }
    }

    static Map<String, String> form(String body) {
        var out = new HashMap<String, String>();
        for (String pair : body.split("&")) {
            String[] kv = pair.split("=", 2);
            if (kv.length == 2) out.put(kv[0], URLDecoder.decode(kv[1], StandardCharsets.UTF_8));
        }
        return out;
    }

    static void reply(HttpExchange x, int code, String body) throws IOException {
        byte[] b = body.getBytes(StandardCharsets.UTF_8);
        x.getResponseHeaders().set("Content-Type", "application/json");
        x.sendResponseHeaders(code, b.length);
        try (var o = x.getResponseBody()) { o.write(b); }
    }
}
