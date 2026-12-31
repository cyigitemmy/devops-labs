FROM python:3.13-alpine AS base
# Our program never installs anything. What is not there cannot be weak
RUN rm -rf /usr/local/lib/python3.13/site-packages/pip* /usr/local/lib/python3.13/ensurepip
WORKDIR /app
COPY app.py .

FROM base AS test
COPY test_app.py .
RUN python -m unittest -v 2>&1 | tee /passed && ! grep -q FAILED /passed

FROM base
COPY --from=test /passed /passed
USER 10001
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
CMD ["python", "app.py"]
