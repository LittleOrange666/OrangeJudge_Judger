FROM ubuntu:22.04 AS builder

WORKDIR /app

# libc6-dev is only a Recommends of gcc, so it is listed explicitly
RUN apt-get update &&\
    apt-get -y install --no-install-recommends gcc libc6-dev make cmake libseccomp-dev python3-venv &&\
    rm -rf /var/lib/apt/lists/*

# Python dependencies go into a venv that the runtime stage copies, so pip never lands in the final image
COPY requirements.txt /app/
RUN python3 -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

COPY Judger /app/Judger

RUN mkdir /app/Judger/build
WORKDIR /app/Judger/build
RUN cmake ..
RUN make

FROM ubuntu:22.04

WORKDIR /app

# runtime only: libseccomp2 for libjudger.so, gcc/g++ (with libc6-dev and libstdc++-dev) for submissions,
# sudo for running as the judge/compile/running users; prlimit comes with util-linux in the base image.
# The languages under /langs are built on ubuntu:22.04 (OrangeJudgeLangs) and rely on its glibc.
RUN apt-get update &&\
    apt-get -y install --no-install-recommends sudo python3 libseccomp2 gcc g++ libc6-dev &&\
    apt-get clean && rm -rf /var/lib/apt/lists/*

RUN useradd judge -u 1500 --system --no-create-home \
    && useradd compile -u 1600 --system --no-create-home \
    && useradd running -u 1700 --system --no-create-home

COPY --from=builder /opt/venv /opt/venv

COPY main.py requirements.txt /app/
COPY modules /app/modules

COPY --from=builder --chmod=755 --link /app/Judger/output/libjudger.so /usr/lib/judger/libjudger.so

# not on PATH on purpose: `python3` inside the container (health check, judged programs) stays the system one
CMD ["/opt/venv/bin/python3", "main.py"]
