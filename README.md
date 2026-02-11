# Nginx Stream 代理部署指南

## 📦 版本信息

- **Nginx**: 1.28.2
- **架构**: aarch64 (ARM64)
- **基础镜像**: CentOS 7
- **模块**: 标准 Stream 模块（TCP/UDP 代理）

## 📁 文件列表

```
docker-nginx/
├── Dockerfile                        ← Docker 构建文件
├── nginx-output/
│   └── nginx/
│       ├── sbin/nginx              ← nginx主程序
│       ├── conf/
│       │   ├── nginx.conf          ← 主配置文件
│       │   └── stream.conf         ← Stream 代理配置
│       ├── html/                   ← 静态文件
│       ├── logs/                   ← 日志目录
│       ├── start.sh                ← 启动脚本
│       └── verify.sh               ← 验证脚本
└── README.md                       ← 本文件
```

## 🚀 快速部署

### 1. 构建 Docker 镜像

```bash
cd docker-nginx
docker build -t nginx-stream:latest .
```

### 2. 运行容器

```bash
# 创建日志目录
mkdir -p /data/fcsale/nginx/nginx-output/nginx/logs/

# 运行容器
docker run -d \
  --name nginx-oracle \
  -p 11521:11521 \
  -v /data/fcsale/nginx/nginx-output/nginx/logs:/data/fcsale/nginx/nginx-output/nginx/logs \
  nginx-stream:latest
```

### 3. 验证启动

```bash
# 查看容器状态
docker ps | grep nginx-oracle

# 验证配置
docker exec nginx-oracle /nginx/verify.sh

# 查看日志
docker logs nginx-oracle
```

## ⚙️ Stream 配置说明

当前配置实现了 **Oracle 数据库代理**：

```nginx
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
```

### 配置说明

- **监听端口**: 11521（Oracle 代理端口）
- **上游服务器**: 127.0.0.1:1521（需修改为实际 Oracle 地址）
- **日志路径**: `/data/fcsale/nginx/nginx-output/nginx/logs/`
- **连接优化**: 适合长连接场景（如 Oracle 数据库）

## 🔧 自定义配置

### 修改上游服务器

编辑 `conf/stream.conf`：

```nginx
upstream oracle_backend {
    # 修改为实际 Oracle 服务器地址
    server 192.168.1.100:1521 weight=5 max_fails=3 fail_timeout=30s;
    # 可添加多个后端实现负载均衡
    server 192.168.1.101:1521 weight=5 max_fails=3 fail_timeout=30s;
}
```

### 添加其他 TCP 代理

```nginx
stream {
    # Oracle 代理（已有）
    upstream oracle_backend {
        server 192.168.1.100:1521;
    }
    
    server {
        listen 11521;
        proxy_pass oracle_backend;
    }
    
    # MySQL 代理示例
    upstream mysql_backend {
        server 192.168.1.200:3306;
    }
    
    server {
        listen 3306;
        proxy_pass mysql_backend;
        proxy_connect_timeout 5s;
    }
    
    # Redis 代理示例
    upstream redis_backend {
        server 192.168.1.300:6379;
    }
    
    server {
        listen 6379;
        proxy_pass redis_backend;
        proxy_timeout 300s;
    }
}
```

## 📊 日志格式

Stream 访问日志格式：

```
$remote_addr [$time_local] $protocol $status $bytes_sent $bytes_received $session_time "$upstream_addr"
```

**示例输出**：
```
192.168.1.50 [11/Feb/2026:08:30:45 +0000] TCP 200 1523 2847 3600.123 "192.168.1.100:1521"
```

**字段说明**：
- `$remote_addr`: 客户端 IP
- `$time_local`: 访问时间
- `$protocol`: 协议（TCP/UDP）
- `$status`: 连接状态
- `$bytes_sent`: 发送字节数
- `$bytes_received`: 接收字节数
- `$session_time`: 会话时长（秒）
- `$upstream_addr`: 后端服务器地址

## 🔒 安全建议

### 1. 限制访问端口

建议通过 Docker 或防火墙限制端口访问：

```bash
# 仅允许特定 IP 访问 11521 端口
docker run -d \
  --name nginx-oracle \
  -p 192.168.1.10:11521:11521 \
  nginx-stream:latest
```

### 2. 防火墙配置

```bash
# 仅允许内网访问
iptables -A INPUT -p tcp --dport 11521 -s 10.0.0.0/8 -j ACCEPT
iptables -A INPUT -p tcp --dport 11521 -s 172.16.0.0/12 -j ACCEPT
iptables -A INPUT -p tcp --dport 11521 -s 192.168.0.0/16 -j ACCEPT
iptables -A INPUT -p tcp --dport 11521 -j DROP
```

## 🔧 常用命令

```bash
# 启动容器
docker start nginx-oracle

# 停止容器
docker stop nginx-oracle

# 进入容器
docker exec -it nginx-oracle /bin/bash

# 查看 Nginx 进程
docker exec nginx-oracle ps aux | grep nginx

# 重载配置（不停止服务）
docker exec nginx-oracle /nginx/sbin/nginx -p /nginx -s reload

# 检查配置
docker exec nginx-oracle /nginx/sbin/nginx -p /nginx -t

# 查看版本和编译模块
docker exec nginx-oracle /nginx/sbin/nginx -V
```

## ❓ 故障排查

### 1. 容器无法启动

```bash
# 查看容器日志
docker logs nginx-oracle

# 检查端口占用
netstat -tlnp | grep 11521
```

### 2. Oracle 连接失败

```bash
# 检查 Nginx 日志
docker exec nginx-oracle tail -f /data/fcsale/nginx/nginx-output/nginx/logs/stream-error.log

# 检查是否能连接到后端 Oracle
docker exec nginx-oracle nc -zv <oracle-ip> 1521

# 确认上游地址配置正确
docker exec nginx-oracle cat /nginx/conf/stream.conf
```

### 3. 日志文件无输出

- 确认日志目录已挂载：`-v /data/fcsale/nginx/nginx-output/nginx/logs:/data/fcsale/nginx/nginx-output/nginx/logs`
- 确认宿主机目录有写权限
- 检查磁盘空间是否充足

## 📚 参考文档

- [Nginx Stream 模块文档](http://nginx.org/en/docs/stream/ngx_stream_core_module.html)
- [Nginx Stream 代理文档](http://nginx.org/en/docs/stream/ngx_stream_proxy_module.html)
- [Docker 官方文档](https://docs.docker.com/)

## 📝 依赖说明

运行时依赖（已在 CentOS 7 镜像中提供）：
- glibc 2.17+
- openssl-libs
- pcre
- zlib

## ⚠️ 注意事项

1. **上游服务器地址**：默认配置为 `127.0.0.1:1521`，部署前必须修改为实际 Oracle 服务器地址
2. **日志目录**：必须挂载到宿主机，否则容器重启后日志丢失
3. **端口冲突**：确保宿主机 11521 端口未被占用
4. **网络连通性**：确保容器内可以访问后端 Oracle 服务器
5. **SELinux**：如宿主机启用 SELinux，可能需要配置相应策略

## 🔄 版本历史

- **v1.0.0**: 初始版本，基于 CentOS 7 + Nginx 1.28.2，支持 Stream TCP 代理
