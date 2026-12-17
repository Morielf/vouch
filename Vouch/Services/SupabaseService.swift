import Foundation
import Supabase

/// The live catalogue. Reads go through RPC functions that return camelCase JSON;
/// a new search goes through the `search` edge function. No sign-in: only the public anon key is used.
final class SupabaseService: VouchService {
    let isDemo = false
    private let client: SupabaseClient

    init(url: URL, anonKey: String) {
        client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
    }

    // MARK: Helpers

    private func rpc<T: Decodable>(_ fn: String, _ params: some Encodable & Sendable) async throws -> T {
        let response = try await client.rpc(fn, params: params).execute()
        return try JSON.decoder.decode(T.self, from: response.data)
    }

    private func rpc<T: Decodable>(_ fn: String) async throws -> T {
        let response = try await client.rpc(fn).execute()
        return try JSON.decoder.decode(T.self, from: response.data)
    }

    /// Turns an edge function error body `{ "message": "…" }` into a readable error.
    private func readable(_ error: Error) -> Error {
        if case let FunctionsError.httpError(code, data) = error {
            struct Body: Decodable { let message: String? }
            if let body = try? JSONDecoder().decode(Body.self, from: data), let message = body.message {
                return VouchError(message: message)
            }
        }
        if (error as? URLError) != nil {
            return VouchError(message: "You seem to be offline. Check your connection and try again.")
        }
        return error
    }


    // MARK: Catalogue

    private struct CategoryParams: Encodable, Sendable { let p_category: String }
    private struct BudgetParams: Encodable, Sendable {
        let p_category: String
        let p_min: Double
        let p_max: Double
        let p_sort: String
    }
    private struct QueryParams: Encodable, Sendable { let p_query: String }
    private struct IdParams: Encodable, Sendable { let p_id: String }

    func categories() async throws -> [ProductCategory] { try await rpc("list_categories") }

    func stores() async throws -> [Store] { try await rpc("list_stores") }

    func categoryProducts(_ slug: String) async throws -> [ProductSummary] {
        try await rpc("category_products", CategoryParams(p_category: slug))
    }

    func budgetTop10(category: String, min: Double, max: Double, sort: BudgetSort) async throws -> [ProductSummary] {
        try await rpc("budget_top10", BudgetParams(p_category: category, p_min: min, p_max: max, p_sort: sort.rawValue))
    }

    func suggestions(_ query: String) async throws -> [ProductSummary] {
        try await rpc("search_products", QueryParams(p_query: query))
    }

    private struct LookupBody: Encodable, Sendable {
        var query: String?
        var url: String?
    }

    func lookup(_ request: LookupRequest) async throws -> LookupResult {
        let body: LookupBody = switch request {
        case .query(let q): LookupBody(query: q)
        case .link(let u): LookupBody(url: u.absoluteString)
        }
        do {
            return try await client.functions.invoke("search", options: FunctionInvokeOptions(body: body), decoder: JSON.decoder)
        } catch {
            throw readable(error)
        }
    }

    func productPage(_ id: String) async throws -> ProductPage {
        let response = try await client.rpc("product_page", params: IdParams(p_id: id)).execute()
        if String(data: response.data, encoding: .utf8) == "null" { throw VouchError.notFound }
        return try JSON.decoder.decode(ProductPage.self, from: response.data)
    }
}
