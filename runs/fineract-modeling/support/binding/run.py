#!/usr/bin/env python3
"""Probe named query binding in a temporary H2 database. No project services."""
from pathlib import Path
import hashlib, os, subprocess, sys, tempfile
here=Path(__file__).resolve().parent
cache=Path(os.getenv('GRADLE_USER_HOME',Path.home()/'.gradle'))/'caches/modules-2/files-2.1'
info=[
    ('org.springframework.data','spring-data-jpa spring-data-commons','4.1.1'),
    ('org.springframework','spring-aop spring-aspects spring-beans spring-context spring-core spring-expression spring-jdbc spring-orm spring-tx','7.0.9'),
    ('org.hibernate.orm','hibernate-core','7.4.5.Final'),
    ('org.hibernate.models','hibernate-models','1.1.1'),
    ('org.jboss.logging','jboss-logging','3.6.3.Final'),
    ('org.jspecify','jspecify','1.0.1'),
    ('org.slf4j','slf4j-api','2.0.18'),
    ('org.aspectj','aspectjweaver','1.9.25.1'),
    ('io.micrometer','micrometer-observation micrometer-commons','1.17.1'),
    ('net.bytebuddy','byte-buddy','1.18.11'),
    ('org.antlr','antlr4-runtime','4.13.2'),
    ('commons-logging','commons-logging','1.3.5'),
    ('jakarta.persistence','jakarta.persistence-api','3.2.0'),
    ('jakarta.transaction','jakarta.transaction-api','2.0.1'),
    ('jakarta.xml.bind','jakarta.xml.bind-api','4.0.5'),
    ('jakarta.inject','jakarta.inject-api','2.0.1'),
]
jars=[]
for group,names,version in info:
    for name in names.split():
        [p]=(cache/group/name/version).glob(f'*/{name}-{version}.jar')
        jars.append(p)
h2=Path(sys.argv[1]).resolve()
if hashlib.sha256(h2.read_bytes()).hexdigest() != '29b70e427cc1c40cdc376283adbb0cc62853073797bb5fe5761f81fe73d57ce0':
    raise SystemExit('Use the H2 2.4.240 JAR')
jars.append(h2)
for p in jars:
    print(hashlib.sha256(p.read_bytes()).hexdigest(),p.name,flush=True)
with tempfile.TemporaryDirectory() as work:
    cp=os.pathsep.join(map(str,jars))
    subprocess.run(['javac','-parameters','-cp',cp,'-d',work,str(here/'BindingProbe.java')],check=True)
    subprocess.run(['java','-cp',work+os.pathsep+cp,'BindingProbe'],check=True)
