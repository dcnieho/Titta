function info = getProjectInfo(this)
    this.clientProject.send(struct('operation','GetProjectInfo'));
    info = waitForResponse(this.clientProject,'GetProjectInfo');
end
