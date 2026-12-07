#!/bin/bash
# Run on the EC2 VM:  sudo bash setup-jenkins-job.sh
# Installs Jenkins plugins, finishes the setup wizard without changing security,
# and creates the "easypick-cd" pipeline job (polls GitHub every 5 minutes).
# The Jenkins "admin" user keeps its password = /var/lib/jenkins/secrets/initialAdminPassword
set -e
cd /tmp

curl -fsSL -o jpm.jar \
  https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/2.17.0/jenkins-plugin-manager-2.17.0.jar

systemctl stop jenkins
java -jar jpm.jar --war /usr/share/java/jenkins.war -d /var/lib/jenkins/plugins \
  --plugins workflow-aggregator git timestamper pipeline-stage-view

V=$(java -jar /usr/share/java/jenkins.war --version)
echo "$V" > /var/lib/jenkins/jenkins.install.lastExecVersion
echo "$V" > /var/lib/jenkins/jenkins.install.UpgradeWizard.state

mkdir -p /var/lib/jenkins/jobs/easypick-cd
# This folder tells the Jenkinsfile that it is running on the EC2 VM
mkdir -p /var/lib/jenkins/easypick
cat > /var/lib/jenkins/jobs/easypick-cd/config.xml <<'XML'
<?xml version='1.1' encoding='UTF-8'?>
<flow-definition plugin="workflow-job">
  <description>EasyPick CD: build and deploy on this EC2 VM</description>
  <keepDependencies>false</keepDependencies>
  <properties>
    <org.jenkinsci.plugins.workflow.job.properties.PipelineTriggersJobProperty>
      <triggers>
        <hudson.triggers.SCMTrigger>
          <spec>H/5 * * * *</spec>
          <ignorePostCommitHooks>false</ignorePostCommitHooks>
        </hudson.triggers.SCMTrigger>
      </triggers>
    </org.jenkinsci.plugins.workflow.job.properties.PipelineTriggersJobProperty>
  </properties>
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition" plugin="workflow-cps">
    <scm class="hudson.plugins.git.GitSCM" plugin="git">
      <configVersion>2</configVersion>
      <userRemoteConfigs>
        <hudson.plugins.git.UserRemoteConfig>
          <url>https://github.com/Risapan/EasyPick_Devops.git</url>
        </hudson.plugins.git.UserRemoteConfig>
      </userRemoteConfigs>
      <branches>
        <hudson.plugins.git.BranchSpec><name>*/main</name></hudson.plugins.git.BranchSpec>
      </branches>
      <doGenerateSubmoduleConfigurations>false</doGenerateSubmoduleConfigurations>
      <submoduleCfg class="empty-list"/>
      <extensions/>
    </scm>
    <scriptPath>Jenkinsfile</scriptPath>
    <lightweight>true</lightweight>
  </definition>
  <triggers/>
  <disabled>false</disabled>
</flow-definition>
XML

# Ubuntu 26.04 mounts /tmp as a small tmpfs (<1 GB); Jenkins then marks the
# built-in node offline for low temp space. Keep Jenkins temp files on disk.
mkdir -p /var/lib/jenkins/tmp /etc/systemd/system/jenkins.service.d
printf '[Service]\nEnvironment="JAVA_OPTS=-Djava.awt.headless=true -Djava.io.tmpdir=/var/lib/jenkins/tmp"\n' \
  > /etc/systemd/system/jenkins.service.d/override.conf
systemctl daemon-reload

chown -R jenkins:jenkins /var/lib/jenkins
systemctl start jenkins
echo "JENKINS-SETUP-DONE: first build starts within ~5 minutes"
echo "Build log: sudo tail -f /var/lib/jenkins/jobs/easypick-cd/builds/1/log"
