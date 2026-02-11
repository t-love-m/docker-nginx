# 多阶段构建 - 使用 CentOS 7 镜像
FROM centos:7 AS builder

# 修复 CentOS 7 仓库配置（使用 vault 镜像源）
RUN sed -i 's|^mirrorlist=|#mirrorlist=|g' /etc/yum.repos.d/CentOS-*.repo && \
    sed -i 's|^#baseurl=http://mirror.centos.org|baseurl=http://vault.centos.org|g' /etc/yum.repos.d/CentOS-*.repo && \
    echo "timeout=300" >> /etc/yum.conf && \
    echo "retries=5" >> /etc/yum.conf

# 安装编译依赖（带重试）
RUN for i in 1 2 3; do \
    yum install -y \
        gcc \
        gcc-c++ \
        make \
        pcre-devel \
        openssl-devel \
        zlib-devel \
        wget \
    && break || sleep 10; \
    done && \
    yum clean all

# 创建工作目录
WORKDIR /usr/src

# 下载nginx源码
RUN wget --timeout=30 --tries=3 https://nginx.org/download/nginx-1.28.2.tar.gz \
    && tar -xzf nginx-1.28.2.tar.gz

# 进入nginx目录
WORKDIR /usr/src/nginx-1.28.2

# 配置编译选项
RUN ./configure \
    --prefix=. \
    --sbin-path=./sbin/nginx \
    --conf-path=./conf/nginx.conf \
    --pid-path=./logs/nginx.pid \
    --error-log-path=./logs/error.log \
    --http-log-path=./logs/access.log \
    --http-client-body-temp-path=./client_body_temp \
    --http-proxy-temp-path=./proxy_temp \
    --http-fastcgi-temp-path=./fastcgi_temp \
    --http-uwsgi-temp-path=./uwsgi_temp \
    --http-scgi-temp-path=./scgi_temp \
    --with-http_ssl_module \
    --with-http_v2_module \
    --with-http_realip_module \
    --with-http_gzip_static_module \
    --with-file-aio \
    --with-http_secure_link_module \
    --with-stream \
    --with-stream_ssl_module \
    --with-stream_realip_module \
    --with-pcre \
    --with-cc-opt='-O2 -fPIC'

# 编译
RUN make -j$(nproc) && \
    echo "=== 验证编译结果 ===" && \
    ls -la /usr/src/nginx-1.28.2/objs/nginx && \
    echo "" && \
    echo "=== Nginx 版本和模块信息 ===" && \
    /usr/src/nginx-1.28.2/objs/nginx -V 2>&1

# 创建安装目录结构（手动复制，不执行make install）
RUN mkdir -p /output/nginx/{conf,html,logs,sbin,client_body_temp,proxy_temp,fastcgi_temp,uwsgi_temp,scgi_temp} && \
    cp /usr/src/nginx-1.28.2/objs/nginx /output/nginx/sbin/ && \
    cp -r /usr/src/nginx-1.28.2/conf/* /output/nginx/conf/ && \
    cp -r /usr/src/nginx-1.28.2/html/* /output/nginx/html/ && \
    cp /usr/src/nginx-1.28.2/LICENSE /output/nginx/

# 创建 stream 配置文件
RUN cat > /output/nginx/conf/stream.conf << 'EOF'
# Stream 流量监控配置
stream {
   # 日志格式定义
  log_format stream_log '$remote_addr [$time_local] '
                          '$protocol $status $bytes_sent $bytes_received '
                          '$session_time "$upstream_addr"';

  access_log /data/fcsale/nginx/nginx-output/nginx/logs/stream-access.log stream_log;
  error_log /data/fcsale/nginx/nginx-output/nginx/logs/stream-error.log;

  upstream oracle_backend {
        server 127.0.0.1:1521 weight=5 max_fails=3 fail_timeout=30s;
  }

  server {
        listen 11521 so_keepalive=on;
        proxy_pass oracle_backend;

        # 连接优化
        proxy_buffer_size 4k;
        proxy_timeout 600s;
        proxy_connect_timeout 10s;
  }
}
EOF

# 在主配置中包含 stream 配置
RUN echo "include /output/nginx/conf/stream.conf;" >> /output/nginx/conf/nginx.conf

# 创建启动脚本（使用 -p 参数指定前缀路径）
RUN cat > /output/nginx/start.sh << 'EOF'
#!/bin/bash
# nginx 启动脚本 - 自动检测路径

# 获取脚本所在目录（nginx目录）
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NGINX_BIN="$SCRIPT_DIR/sbin/nginx"
NGINX_CONF="$SCRIPT_DIR/conf/nginx.conf"

# 检查nginx可执行文件
if [ ! -f "$NGINX_BIN" ]; then
    echo "错误：找不到nginx可执行文件: $NGINX_BIN"
    exit 1
fi

# 创建必要的目录
mkdir -p "$SCRIPT_DIR/logs"
mkdir -p "$SCRIPT_DIR/client_body_temp"
mkdir -p "$SCRIPT_DIR/proxy_temp"
mkdir -p "$SCRIPT_DIR/fastcgi_temp"
mkdir -p "$SCRIPT_DIR/uwsgi_temp"
mkdir -p "$SCRIPT_DIR/scgi_temp"

echo "nginx安装路径: $SCRIPT_DIR"
echo "启动nginx..."

# 启动nginx（使用 -p 参数指定前缀路径）
"$NGINX_BIN" -p "$SCRIPT_DIR" -c "$NGINX_CONF" "$@"
EOF

# 设置启动脚本权限并创建验证脚本
RUN chmod +x /output/nginx/start.sh && \
    cat > /output/nginx/verify.sh << 'EOF'
#!/bin/bash
# 验证 nginx 配置

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
NGINX_BIN="$SCRIPT_DIR/sbin/nginx"

echo "=== Nginx 版本和编译信息 ==="
"$NGINX_BIN" -V 2>&1

echo ""
echo "=== 验证配置文件 ==="
"$NGINX_BIN" -t -p "$SCRIPT_DIR" -c "$SCRIPT_DIR/conf/nginx.conf"
EOF

RUN chmod +x /output/nginx/verify.sh

# 第二阶段：创建可复制的结果
FROM scratch AS export

# 从构建阶段复制编译好的nginx
COPY --from=builder /output/nginx /nginx
