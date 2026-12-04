FROM devkitpro/devkitppc:latest

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      build-essential \
      pkg-config \
      python3 \
      zlib1g-dev && \
    (apt-get install -y --no-install-recommends bsdextrautils || \
     apt-get install -y --no-install-recommends bsdmainutils) && \
    rm -rf /var/lib/apt/lists/*

ENV DEVKITPRO=/opt/devkitpro
ENV DEVKITPPC=/opt/devkitpro/devkitPPC
ENV PATH="/opt/devkitpro/tools/bin:/opt/devkitpro/devkitPPC/bin:${PATH}"

WORKDIR /sm64

CMD ["./build-wii.sh", "--backend", "native"]
