function d= externalDir(varargin)
% Path in one of the repositories that CADynTurb uses as git submodules (folder external), e.g.
% externalDir('CADyn', 'src'). The only place that knows where these repositories are.
d= fullfile(fileparts(fileparts(mfilename('fullpath'))), 'external', varargin{:});
end
