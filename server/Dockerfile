FROM python:3.13-slim
WORKDIR /app
COPY gloop_world_server.py raid_battle.py swim_course.py ./
# Mount persistent storage here, otherwise every redeploy forgets all creatures.
RUN mkdir /data && chown nobody:nogroup /data
USER nobody
ENV PYTHONUNBUFFERED=1 \
	GLOOP_WORLD_HOST=0.0.0.0 \
	GLOOP_WORLD_PORT=8787 \
	GLOOP_WORLD_DB=/data/gloop.db \
	GLOOP_TRUST_PROXY=1
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
	CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen('http://127.0.0.1:' + os.environ['GLOOP_WORLD_PORT'] + '/v1/health', timeout=4)"]
CMD ["python", "gloop_world_server.py"]
