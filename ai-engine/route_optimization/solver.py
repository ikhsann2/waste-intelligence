"""Urutan kunjungan dan pembagian tugas (Vehicle Routing Problem) dengan OR-Tools.

Batas yang dihormati: kapasitas kendaraan, jam kerja, jumlah lokasi per petugas, dan jenis sampah yang boleh ditangani.
Lokasi yang tidak muat dilepas dengan jujur (`dropped`); yang prioritasnya tinggi paling akhir dilepas.
"""
from ortools.constraint_solver import pywrapcp, routing_enums_pb2


def solve(distance, duration, demands, priorities, vehicles, service=420, end_index=None, time_limit=3, allowed=None) -> dict:
    n, last = len(distance), end_index
    depot_end = last if last is not None else n  # simpul semu: selesai di mana saja
    size = n if last is not None else n + 1
    m = pywrapcp.RoutingIndexManager(size, len(vehicles), [0] * len(vehicles), [depot_end] * len(vehicles))
    r = pywrapcp.RoutingModel(m)
    stops = [i for i in range(1, n) if i != last]

    def travel(a, b):
        return 0 if b >= n or a >= n else int(duration[a][b])

    def time_cb(i, j):
        a, b = m.IndexToNode(i), m.IndexToNode(j)
        return travel(a, b) + (service if a in stop_set else 0)

    stop_set = set(stops)
    t = r.RegisterTransitCallback(time_cb)
    r.SetArcCostEvaluatorOfAllVehicles(t)
    r.AddDimension(t, 0, 7 * 86400, True, 'waktu')
    time = r.GetDimensionOrDie('waktu')
    load_cb = r.RegisterUnaryTransitCallback(lambda i: int(round(demands[m.IndexToNode(i) - 1])) if m.IndexToNode(i) in stop_set else 0)
    r.AddDimensionWithVehicleCapacity(load_cb, 0, [int(min(v['capacity'], 2_000_000_000)) for v in vehicles], True, 'muatan')
    one = r.RegisterUnaryTransitCallback(lambda i: 1 if m.IndexToNode(i) in stop_set else 0)
    r.AddDimensionWithVehicleCapacity(one, 0, [int(v.get('maxStops') or n) for v in vehicles], True, 'jumlah')
    for k, v in enumerate(vehicles):
        time.CumulVar(r.End(k)).SetMax(int(v['seconds']))
    for s in stops:
        r.AddDisjunction([m.NodeToIndex(s)], 200_000 * (1 + 3 * int(priorities[s - 1])))
        if allowed is not None:
            r.VehicleVar(m.NodeToIndex(s)).SetValues([-1, *allowed[s - 1]])
        # Prioritas tinggi didatangi lebih awal.
        if priorities[s - 1]:
            time.SetCumulVarSoftUpperBound(m.NodeToIndex(s), 1800, int(priorities[s - 1]))
    p = pywrapcp.DefaultRoutingSearchParameters()
    p.first_solution_strategy = routing_enums_pb2.FirstSolutionStrategy.PARALLEL_CHEAPEST_INSERTION
    p.local_search_metaheuristic = routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH
    p.time_limit.FromMilliseconds(int(1000 * (time_limit if len(stops) > 8 else min(time_limit, 1))))
    sol = r.SolveWithParameters(p)
    if sol is None:
        raise ValueError('Rute tidak ditemukan dengan batas yang diberikan')
    routes, seen = [], set()
    for k in range(len(vehicles)):
        i, order, arrive, dist, load = r.Start(k), [], [], 0, 0.0
        while not r.IsEnd(i):
            j = sol.Value(r.NextVar(i))
            a, b = m.IndexToNode(i), m.IndexToNode(j)
            if b < n and (order or a == 0 or a in stop_set):
                dist += int(distance[a][b]) if not (r.IsEnd(j) and not order) else 0
            if b in stop_set:
                order.append(b); seen.add(b); load += demands[b - 1]; arrive.append(int(sol.Value(time.CumulVar(j))))
            i = j
        routes.append({'vehicle': k, 'stops': order, 'distance': dist, 'duration': int(sol.Value(time.CumulVar(r.End(k)))) if order else 0, 'load': round(load, 1), 'arrivals': arrive})
    return {'routes': routes, 'dropped': [s for s in stops if s not in seen], 'solver': 'OR-Tools'}
