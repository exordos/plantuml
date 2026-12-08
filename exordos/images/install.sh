#!/usr/bin/env bash

# Copyright 2026 Eugene Frolov.
#
# All Rights Reserved.
#
#    Licensed under the Apache License, Version 2.0 (the "License"); you may
#    not use this file except in compliance with the License. You may obtain
#    a copy of the License at
#
#         http://www.apache.org/licenses/LICENSE-2.0
#
#    Unless required by applicable law or agreed to in writing, software
#    distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
#    WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
#    License for the specific language governing permissions and limitations
#    under the License.

set -eu
set -x
set -o pipefail

# Pinned release: bump when upgrading (see https://github.com/plantuml/plantuml/releases).
PLANTUML_VERSION="1.2026.2"
TOMCAT_VERSION="10.1.62"
TOMCAT_SHA512="ca776bf4045d3eadc2ede1b9bb2c33fc52ce1d102b63ca635ec6c0e515140027c6be7a15b2c1e1d8d8692aeaf25a72de99ca0f14135c3e1d163eedaf3dac5a54"
PLANTUML_SHA256="792b11fed2caa0f8fd7d364bab65ac5391dcdf1d4af80c54fb12dd9e385c7bb2"

sudo apt update
sudo apt dist-upgrade -y
sudo apt install -y ca-certificates graphviz openjdk-21-jre-headless wget

sudo install -d -m 0755 /opt/plantuml/tomcat
build_dir="$(mktemp -d)"
trap 'rm -rf -- "$build_dir"' EXIT
wget -qO "${build_dir}/tomcat.tar.gz" \
  "https://archive.apache.org/dist/tomcat/tomcat-10/v${TOMCAT_VERSION}/bin/apache-tomcat-${TOMCAT_VERSION}.tar.gz"
printf '%s  %s\n' "$TOMCAT_SHA512" "${build_dir}/tomcat.tar.gz" | sha512sum -c -
sudo tar -xzf "${build_dir}/tomcat.tar.gz" --strip-components=1 \
  --exclude='*/webapps/*' -C /opt/plantuml/tomcat
sudo install -d -m 0755 /opt/plantuml/tomcat/webapps
# Deployed as ROOT: the manifest publishes the node on its own DNS name
# through the realm LB, so the editor and its relative static assets, form
# submissions and rendering endpoints have to answer at the site root.
wget -qO "${build_dir}/plantuml.war" \
  "https://github.com/plantuml/plantuml-server/releases/download/v${PLANTUML_VERSION}/plantuml-jsp-v${PLANTUML_VERSION}.war"
printf '%s  %s\n' "$PLANTUML_SHA256" "${build_dir}/plantuml.war" | sha256sum -c -
sudo install -m 0644 "${build_dir}/plantuml.war" /opt/plantuml/tomcat/webapps/ROOT.war

sudo tee /opt/plantuml/tomcat/conf/server.xml >/dev/null <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<Server port="-1">
  <Service name="PlantUML">
    <Connector port="8080" protocol="HTTP/1.1" URIEncoding="UTF-8" />
    <Engine name="PlantUML" defaultHost="localhost">
      <Host name="localhost" appBase="webapps" autoDeploy="false">
        <Valve className="org.apache.catalina.valves.RemoteIpValve"
               remoteIpHeader="x-forwarded-for"
               protocolHeader="x-forwarded-proto"
               portHeader="x-forwarded-port" />
      </Host>
    </Engine>
  </Service>
</Server>
EOF
sudo tee /opt/plantuml/tomcat/bin/setenv.sh >/dev/null <<'EOF'
CATALINA_OPTS="-Djava.awt.headless=true"
export CATALINA_OPTS
EOF

if ! id -u plantuml >/dev/null 2>&1; then
  sudo useradd --system --home /opt/plantuml --shell /usr/sbin/nologin plantuml
fi

sudo chown -R plantuml:plantuml /opt/plantuml
