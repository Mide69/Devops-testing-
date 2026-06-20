# DEMO-FLAW #5 (container + IaC scanning -> trivy/checkov):
# Running as root and using a fat base image are findings. The fixes are shown
# as comments so you can flip them and re-scan.

FROM python:3.12-slim
# Better: FROM python:3.12-alpine  (smaller attack surface)

WORKDIR /app
COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app/ .

# DEMO-FLAW: no non-root user. Uncomment the next two lines to fix:
# RUN adduser --disabled-password --gecos "" appuser
# USER appuser

EXPOSE 8080
CMD ["python", "main.py"]
