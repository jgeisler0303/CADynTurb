function fig= ocpPlotTrajectories(trajs, labels, display, steady, varargin)
% Plots trajectories of ocpSolve: one panel per signal, one line per trajectory.
%
% trajs    cell of trajectories
% labels   cell of legend entries, {} for no legend
% display  struct array: .name (state, input or output), .factor, .label
% steady   steady-state optimum (ocpSteadyOptimum) as dashed line, a cell with one per trajectory, or []
% options  'Visible' ('on' or 'off'), 'Title'

o= struct('Visible', 'on', 'Title', '');
for i= 1:2:numel(varargin)
    o.(varargin{i})= varargin{i+1};
end
if ~iscell(steady)
    steady= repmat({steady}, size(trajs));
end

fig= figure('Visible', o.Visible, 'Units', 'centimeters', 'Position', [0 0 18 4+3.2*numel(display)]);
tl= tiledlayout(fig, numel(display), 1, 'TileSpacing', 'compact', 'Padding', 'compact');
if ~isempty(o.Title)
    title(tl, o.Title, 'Interpreter', 'none')
end
co= lines(max(numel(trajs), 1));
for d= 1:numel(display)
    ax= nexttile(tl);
    hold(ax, 'on')
    grid(ax, 'on')
    h= gobjects(1, numel(trajs));
    for i= 1:numel(trajs)
        [v, t, is_u]= signal(trajs{i}, display(d).name);
        if is_u
            h(i)= stairs(ax, t, [v v(end)]*display(d).factor, 'Color', co(i, :));
        else
            h(i)= plot(ax, t, v*display(d).factor, 'Color', co(i, :));
        end
        if ~isempty(steady{i})
            vs= static_value(steady{i}, trajs{i}, display(d).name);
            if ~isempty(vs)
                plot(ax, t([1 end]), [vs vs]*display(d).factor, '--', 'Color', co(i, :));
            end
        end
    end
    ylabel(ax, display(d).label, 'Interpreter', 'none')
    if d<numel(display)
        ax.XTickLabel= [];
    else
        xlabel(ax, 'time (s)')
    end
end
if ~isempty(labels)
    legend(ax, h, labels, 'Location', 'southoutside', 'Orientation', 'horizontal', 'Interpreter', 'none', 'NumColumns', min(numel(labels), 6));
end
linkaxes(findobj(fig, 'Type', 'axes'), 'x')
end


function [v, t, is_u]= signal(tr, name)
is_u= false;
t= tr.t;
i= find(strcmp(tr.x_names, name), 1);
if ~isempty(i)
    v= tr.x(i, :);
    return
end
i= find(strcmp(tr.y_names, name), 1);
if ~isempty(i)
    v= tr.y(i, :);
    return
end
i= find(strcmp(tr.u_names, name), 1);
if ~isempty(i)
    v= tr.u(i, :);
    is_u= true;
    return
end
error('ocpPlotTrajectories: unknown signal "%s"', name)
end


function vs= static_value(so, tr, name)
vs= [];
i= find(strcmp(tr.x_names, name), 1);
if ~isempty(i)
    vs= so.x(i);
    return
end
i= find(strcmp(tr.y_names, name), 1);
if ~isempty(i) && isfield(so, 'y')
    vs= so.y(i);
end
end
