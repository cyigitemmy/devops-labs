"""One payment as a trace: three spans with one number."""
import time

from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import SimpleSpanProcessor, SpanExporter


class Print(SpanExporter):
    """In production, an OTLP exporter sends the spans to a collector."""
    def export(self, spans):
        for s in spans:
            print(f"trace {s.context.trace_id:032x}  "
                  f"{(s.end_time - s.start_time) / 1e6:>4.0f} ms  {s.name}")


provider = TracerProvider()
provider.add_span_processor(SimpleSpanProcessor(Print()))
trace.set_tracer_provider(provider)
tracer = trace.get_tracer("fees-desk")

with tracer.start_as_current_span("POST /payments") as payment:
    payment.set_attribute("http.request.method", "POST")
    with tracer.start_as_current_span("INSERT payments"):
        time.sleep(0.03)
    with tracer.start_as_current_span("LPUSH receipts"):
        time.sleep(0.4)             # the queue is slow today
