#!/usr/bin/env python3
"""Exercise Spring Batch with the dependencies already in the Gradle user cache."""
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
cache = Path(os.getenv('GRADLE_USER_HOME', Path.home() / '.gradle')) / 'caches/modules-2/files-2.1'
jars = []
for group, names, version in [
    ('org.springframework.batch', ['spring-batch-core','spring-batch-infrastructure'], '6.0.5'),
    ('org.springframework', ['spring-' + x for x in ['tx','core','context','aop','beans','expression','jdbc']], '7.0.9'),
    ('io.micrometer', ['micrometer-observation','micrometer-commons','micrometer-core'], '1.17.1'),
    ('org.jspecify', ['jspecify'], '1.0.1'),
    ('commons-logging', ['commons-logging'], '1.3.5'),
]:
    for name in names:
        [jar] = (cache/group/name/version).glob(f'*/{name}-{version}.jar')
        print(hashlib.sha256(jar.read_bytes()).hexdigest(), jar.name, flush=True)
        jars.append(str(jar))
with tempfile.TemporaryDirectory() as work:
    cp = os.pathsep.join(jars)
    subprocess.run(['javac', '-cp', cp, '-d', work, str(here/'StepProbe.java')], check=True)
    subprocess.run(['java', '-cp', work + os.pathsep + cp, 'StepProbe'], check=True)
